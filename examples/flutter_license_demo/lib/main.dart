import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:license_sdk/license_sdk.dart';

const issuer = String.fromEnvironment('LM_ISSUER');
const kid = String.fromEnvironment('LM_KID');
const publicKey = String.fromEnvironment('LM_PUBLIC_KEY');
const product = String.fromEnvironment(
  'LM_PRODUCT',
  defaultValue: 'com.example.inventory',
);

void main() {
  runApp(const DemoApp());
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'LicenceManager Pilot',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const DemoPage(),
      );
}

class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> {
  LicenseManager? manager;
  String message = 'Comprobando licencia local…';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    try {
      if (issuer.isEmpty || kid.isEmpty || publicKey.isEmpty) {
        throw StateError('Configura LM_ISSUER, LM_KID y LM_PUBLIC_KEY.');
      }
      final platform = switch (defaultTargetPlatform) {
        TargetPlatform.android => 'android',
        TargetPlatform.windows => 'windows',
        _ => throw UnsupportedError('Este piloto admite Android y Windows.'),
      };
      manager = LicenseManager(
        productId: product,
        issuerId: issuer,
        platform: platform,
        trustedPublicKeys: {kid: publicKey},
      );
      _check();
    } on Object catch (error) {
      message = error.toString();
    }
  }

  Future<void> _run(Future<String> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    String result;
    try {
      result = await action();
    } on Object catch (error) {
      result = 'Error: $error';
    }
    if (!mounted) return;
    setState(() {
      message = result;
      busy = false;
    });
  }

  Future<String> _status() async {
    final status = await manager!.checkLicense();
    if (status.isValid) {
      final license = status.license!;
      return 'Licencia válida: ${license.licenseId}\n'
          'Plan: ${license.plan}\n'
          'Vence: ${license.expiresAt?.toIso8601String() ?? "Ilimitada"}';
    }
    if (status.isMissing) return 'Sin licencia. Genera una solicitud.';
    return 'Licencia inválida: ${status.message}';
  }

  Future<void> _check() => _run(_status);

  Future<String> _export() async {
    final request = await manager!.createActivationRequestFile();
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Guardar solicitud',
      fileName: 'activation.req',
      bytes: Uint8List.fromList(utf8.encode(request)),
    );
    return path == null ? 'Exportación cancelada.' : 'Solicitud guardada.';
  }

  Future<String> _import() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      allowMultiple: false,
      withData: true,
    );
    if (result == null) return 'Importación cancelada.';
    final bytes = result.files.single.bytes;
    if (bytes == null || bytes.length > 32000) {
      throw const FormatException('Archivo vacío o demasiado grande.');
    }
    await manager!.importLicense(utf8.decode(bytes));
    return _status();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = manager != null && !busy;
    return Scaffold(
      appBar: AppBar(title: const Text('LicenceManager · Piloto')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Producto: $product'),
                const SizedBox(height: 16),
                SelectableText(message),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: enabled ? () => _run(_export) : null,
                  child: const Text('Exportar solicitud .req'),
                ),
                OutlinedButton(
                  onPressed: enabled ? () => _run(_import) : null,
                  child: const Text('Importar licencia .lic'),
                ),
                OutlinedButton(
                  onPressed: enabled ? _check : null,
                  child: const Text('Verificar sin conexión'),
                ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
