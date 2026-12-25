import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:carrito_el_torreon/main.dart';

void main() {
  const speechChannel = MethodChannel('plugin.csdcorp.com/speech_to_text');
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(speechChannel, (call) async {
      if (call.method == 'initialize') return false;
      return null;
    });

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = await Directory.systemTemp.createTemp('torreon_test_');
    await databaseFactory.setDatabasesPath(tempDir.path);
    await DatabaseService.db;
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(speechChannel, null);
    final db = await DatabaseService.db;
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: ListaPreciosApp()),
    );
    // Verifica que la AppBar con el título carga correctamente
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('El Torreón'),
      ),
      findsOneWidget,
    );

    // Espera a que terminen las consultas SQLite iniciadas en initState/build
    // para evitar timers pendientes de sqflite al finalizar el test.
    await tester.runAsync(() async {
      final db = await DatabaseService.db;
      await db.rawQuery('SELECT 1');
    });
    await tester.pump();
  });
}