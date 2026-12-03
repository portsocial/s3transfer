import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:s3_transfer/s3_transfer.dart';
import 'package:s3_transfer_flutter/s3_transfer_flutter.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  static const _isWasm = bool.fromEnvironment('dart.tool.dart2wasm');
  static const _grpcWebEndpoint = String.fromEnvironment(
    'S3TRANSFER_GRPC_WEB_ENDPOINT',
  );
  String _platformVersion = 'Unknown';
  String _grpcWebStatus = 'Not configured';
  final _s3TransferFlutterPlugin = S3TransferFlutter();

  @override
  void initState() {
    super.initState();
    initPlatformState();
  }

  // Platform messages are asynchronous, so we initialize in an async method.
  Future<void> initPlatformState() async {
    String platformVersion;
    // Platform messages may fail, so we use a try/catch PlatformException.
    // We also handle the message potentially returning null.
    if (kIsWeb) {
      platformVersion = 'Web browser';
    } else {
      try {
        platformVersion =
            await _s3TransferFlutterPlugin.getPlatformVersion() ??
            'Unknown platform version';
      } on PlatformException {
        platformVersion = 'Failed to get platform version.';
      }
    }
    var grpcWebStatus = 'Not configured';
    if (kIsWeb && _grpcWebEndpoint.isNotEmpty) {
      final provider = GrpcTransferAuthorizationProvider.web(
        endpoint: Uri.parse(_grpcWebEndpoint),
        requestTimeout: const Duration(seconds: 5),
      );
      try {
        final authorization = await provider.authorizeDownload(
          const DownloadAuthorizationRequest(
            clientTransferId: 'flutter-browser-example',
            objectId: 'browser-example',
          ),
        );
        grpcWebStatus = 'Authorized ${authorization.request.method.name}';
      } on S3TransferException catch (error) {
        grpcWebStatus = 'Failed: ${error.code}';
      } finally {
        await provider.close();
      }
    }

    // If the widget was removed from the tree while the asynchronous platform
    // message was in flight, we want to discard the reply rather than calling
    // setState to update our non-existent appearance.
    if (!mounted) return;

    setState(() {
      _platformVersion = platformVersion;
      _grpcWebStatus = grpcWebStatus;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('Plugin example app')),
        body: Center(
          child: Text(
            'Running on: $_platformVersion\n'
            'Compiler: ${kIsWeb ? (_isWasm ? 'WebAssembly' : 'JavaScript') : 'Native'}\n'
            'gRPC-Web: $_grpcWebStatus',
            key: const Key('runtime-indicator'),
          ),
        ),
      ),
    );
  }
}
