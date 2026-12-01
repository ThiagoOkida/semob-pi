import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<bool> salvarArquivo(String nome, Uint8List bytes) async {
  final caminho = await FilePicker.platform.saveFile(dialogTitle: 'Salvar relatório', fileName: nome, bytes: bytes);
  return caminho != null;
}
