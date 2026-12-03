import Flutter
import Foundation
import UIKit

public class S3TransferFlutterPlugin: NSObject, FlutterPlugin, S3TransferFlutterPluginApi,
  URLSessionDataDelegate, URLSessionDownloadDelegate
{
  private final class State {
    let direction: String
    let filePath: String
    let maxBytes: Int64
    var state = "queued"
    var bytesTransferred: Int64 = 0
    var totalBytes: Int64?
    var etag: String?
    var errorCode: String?
    var errorMessage: String?
    weak var task: URLSessionTask?

    init(direction: String, filePath: String, maxBytes: Int64, totalBytes: Int64?) {
      self.direction = direction
      self.filePath = filePath
      self.maxBytes = maxBytes
      self.totalBytes = totalBytes
    }
  }

  private let lock = NSLock()
  private var states: [String: State] = [:]
  private lazy var session: URLSession = {
    let configuration = URLSessionConfiguration.background(
      withIdentifier: "com.portsocial.s3_transfer_flutter.background"
    )
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    configuration.waitsForConnectivity = true
    configuration.sessionSendsLaunchEvents = true
    return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
  }()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = S3TransferFlutterPlugin()
    S3TransferFlutterPluginApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  public func getPlatformVersion() throws -> String {
    return "iOS " + UIDevice.current.systemVersion
  }

  func startBackgroundTransfer(request: BackgroundTransferStart) throws -> String {
    guard request.direction == "upload" || request.direction == "download" else {
      throw PigeonError(code: "invalid_argument", message: "unsupported transfer direction", details: nil)
    }
    guard let url = URL(string: request.url),
      url.scheme?.lowercased() == "https",
      url.host != nil,
      url.user == nil,
      url.password == nil,
      url.fragment == nil
    else {
      throw PigeonError(code: "invalid_argument", message: "background transfer requires HTTPS", details: nil)
    }
    if request.direction == "upload" {
      let values = try FileManager.default.attributesOfItem(atPath: request.filePath)
      guard let fileSize = values[.size] as? Int64,
        request.contentLength == nil || request.contentLength == fileSize
      else {
        throw PigeonError(code: "invalid_argument", message: "signed upload length does not match file", details: nil)
      }
    }
    var urlRequest = URLRequest(url: url)
    urlRequest.httpMethod = request.direction == "upload" ? "PUT" : "GET"
    let forbiddenHeaders: Set<String> = [
      "authorization", "connection", "cookie", "host", "proxy-authorization",
      "transfer-encoding", "upgrade", "x-amz-security-token",
    ]
    for (name, value) in request.headers {
      if forbiddenHeaders.contains(name.lowercased()) || name.contains("\n") || name.contains("\r")
        || value.contains("\n") || value.contains("\r")
      {
        throw PigeonError(code: "invalid_argument", message: "background transfer headers are unsafe", details: nil)
      }
      urlRequest.setValue(value, forHTTPHeaderField: name)
    }
    let state = State(
      direction: request.direction,
      filePath: request.filePath,
      maxBytes: request.maxBytes ?? Int64.max,
      totalBytes: request.contentLength
    )
    let task: URLSessionTask
    if request.direction == "upload" {
      task = session.uploadTask(with: urlRequest, fromFile: URL(fileURLWithPath: request.filePath))
    } else {
      task = session.downloadTask(with: urlRequest)
    }
    task.taskDescription = request.transferId
    state.task = task
    lock.lock()
    states[request.transferId] = state
    lock.unlock()
    state.state = "transferring"
    task.resume()
    return request.transferId
  }

  func getBackgroundTransferSnapshot(transferId: String) throws -> BackgroundTransferSnapshot {
    lock.lock()
    let state = states[transferId]
    lock.unlock()
    guard let state else {
      return BackgroundTransferSnapshot(
        transferId: transferId,
        state: "failed",
        bytesTransferred: 0,
        totalBytes: nil,
        etag: nil,
        errorCode: "unknown_transfer",
        errorMessage: "native transfer state is unavailable"
      )
    }
    lock.lock()
    defer { lock.unlock() }
    return BackgroundTransferSnapshot(
      transferId: transferId,
      state: state.state,
      bytesTransferred: state.bytesTransferred,
      totalBytes: state.totalBytes,
      etag: state.etag,
      errorCode: state.errorCode,
      errorMessage: state.errorMessage
    )
  }

  func cancelBackgroundTransfer(transferId: String) throws {
    lock.lock()
    let state = states[transferId]
    if let state, state.state != "completed", state.state != "failed" {
      state.state = "cancelled"
    }
    lock.unlock()
    state?.task?.cancel()
  }

  public func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }

  public func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didSendBodyData bytesSent: Int64,
    totalBytesSent: Int64,
    totalBytesExpectedToSend: Int64
  ) {
    updateProgress(taskDescription: task.taskDescription, bytes: totalBytesSent, total: totalBytesExpectedToSend)
  }

  public func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    guard let state = state(for: downloadTask.taskDescription) else { return }
    lock.lock()
    state.bytesTransferred = totalBytesWritten
    state.totalBytes =
      totalBytesExpectedToWrite == NSURLSessionTransferSizeUnknown ? nil : totalBytesExpectedToWrite
    let exceedsLimit = totalBytesWritten > state.maxBytes
    lock.unlock()
    if exceedsLimit {
      downloadTask.cancel()
      lock.lock()
      state.state = "failed"
      state.errorCode = "capacity_limit"
      state.errorMessage = "download exceeds configured disk limit"
      lock.unlock()
    }
  }

  public func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    guard let transferId = downloadTask.taskDescription,
      let state = state(for: transferId)
    else {
      return
    }
    guard let response = downloadTask.response as? HTTPURLResponse,
      (200...299).contains(response.statusCode)
    else {
      fail(transferId: transferId, code: "http_status", message: httpFailure(downloadTask.response))
      return
    }
    do {
      let target = URL(fileURLWithPath: state.filePath)
      try FileManager.default.createDirectory(
        at: target.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      if FileManager.default.fileExists(atPath: target.path) {
        try FileManager.default.removeItem(at: target)
      }
      try FileManager.default.moveItem(at: location, to: target)
      lock.lock()
      state.state = "completed"
      state.etag = response.value(forHTTPHeaderField: "ETag")
      lock.unlock()
    } catch {
      fail(transferId: transferId, code: "file_commit", message: "download could not be committed")
    }
  }

  public func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: Error?
  ) {
    guard let transferId = task.taskDescription else { return }
    if let error {
      if (error as NSError).code == NSURLErrorCancelled {
        lock.lock()
        if let state = states[transferId],
          state.state != "completed",
          state.state != "failed"
        {
          state.state = "cancelled"
        }
        lock.unlock()
      } else {
        fail(transferId: transferId, code: "url_session", message: "native background request failed")
      }
      return
    }
    guard let response = task.response as? HTTPURLResponse,
      (200...299).contains(response.statusCode)
    else {
      fail(transferId: transferId, code: "http_status", message: httpFailure(task.response))
      return
    }
    guard let state = state(for: transferId),
      state.direction == "upload"
    else {
      return
    }
    lock.lock()
    state.state = "completed"
    state.etag = response.value(forHTTPHeaderField: "ETag")
    lock.unlock()
  }

  private func updateProgress(taskDescription: String?, bytes: Int64, total: Int64) {
    guard let state = state(for: taskDescription) else { return }
    lock.lock()
    state.bytesTransferred = bytes
    if total != NSURLSessionTransferSizeUnknown {
      state.totalBytes = total
    }
    lock.unlock()
  }

  private func state(for transferId: String?) -> State? {
    guard let transferId else { return nil }
    lock.lock()
    defer { lock.unlock() }
    return states[transferId]
  }

  private func fail(transferId: String, code: String, message: String) {
    lock.lock()
    defer { lock.unlock() }
    guard let state = states[transferId] else { return }
    if state.state != "cancelled" {
      state.state = "failed"
      state.errorCode = code
      state.errorMessage = message
    }
  }

  private func httpFailure(_ response: URLResponse?) -> String {
    guard let response = response as? HTTPURLResponse else {
      return "native transfer returned no HTTP response"
    }
    return "HTTP \(response.statusCode)"
  }
}
