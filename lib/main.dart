import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart';
import 'package:share_plus/share_plus.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';

// ─────────────────────────────────────────────
// MODELOS
// ─────────────────────────────────────────────

String formatearCantidad(double cantidad) {
  if (cantidad == cantidad.truncateToDouble()) {
    return cantidad.toInt().toString();
  }

  return cantidad
      .toStringAsFixed(2)
      .replaceAll('.', ',')
      .replaceAll(RegExp(r',?0+$'), '');
}
class Producto {
  final int? id;
  final String codigo;
  final String barra;
  final String desc;
  final String marca;
  final String mayor;
  final String minor;
  final String prov;
  final double stock;
  final double stockMinimo;
  final double stockObjetivo;
  final String unidadMedida;

  const Producto({
    this.id,
    required this.codigo,
    required this.barra,
    required this.desc,
    required this.marca,
    required this.mayor,
    required this.minor,
    required this.prov,
    this.stock = 0.0,
    this.stockMinimo = 0.0,
    this.stockObjetivo = 0.0,
    this.unidadMedida = 'unidad',
  });

  bool get stockBajo =>
      stockMinimo > 0 && stock <= stockMinimo && stock > 0;

  bool get sinStock => stock <= 0;

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'codigo': codigo,
        'barra': barra,
        'desc': desc,
        'marca': marca,
        'mayor': mayor,
        'minor': minor,
        'prov': prov,
        'stock': stock,
        'stock_objetivo': stockObjetivo,
        'stock_minimo': stockMinimo,
        'unidad_medida': unidadMedida,
      };

  factory Producto.fromMap(Map<String, dynamic> m) => Producto(
        id: m['id'] as int?,
        codigo: m['codigo'] as String? ?? '',
        barra: m['barra'] as String? ?? '',
        desc: m['desc'] as String? ?? '',
        marca: m['marca'] as String? ?? '',
        mayor: m['mayor'] as String? ?? '0,00',
        minor: m['minor'] as String? ?? '0,00',
        prov: m['prov'] as String? ?? '',
        stock: (m['stock'] as num?)?.toDouble() ?? 0.0,
        stockObjetivo:
            (m['stock_objetivo'] as num?)?.toDouble() ?? 0.0,
        stockMinimo:
            (m['stock_minimo'] as num?)?.toDouble() ?? 0.0,
        unidadMedida: m['unidad_medida'] as String? ?? 'unidad',
      );

  Producto copyWith({
    int? id,
    String? codigo,
    String? barra,
    String? desc,
    String? marca,
    String? mayor,
    String? minor,
    String? prov,
    double? stock,
    double? stockObjetivo,
    double? stockMinimo,
    String? unidadMedida,
  }) =>
      Producto(
        id: id ?? this.id,
        codigo: codigo ?? this.codigo,
        barra: barra ?? this.barra,
        desc: desc ?? this.desc,
        marca: marca ?? this.marca,
        mayor: mayor ?? this.mayor,
        minor: minor ?? this.minor,
        prov: prov ?? this.prov,
        stock: stock ?? this.stock,
        stockObjetivo: stockObjetivo ?? this.stockObjetivo,
        stockMinimo: stockMinimo ?? this.stockMinimo,
        unidadMedida: unidadMedida ?? this.unidadMedida,
      );
}

class MovimientoStock {
  final int? id;
  final int productoId;
  final String productoDesc;
  final String tipo;
  final double cantidad;
  final String motivo;
  final DateTime fecha;

  const MovimientoStock({
    this.id,
    required this.productoId,
    required this.productoDesc,
    required this.tipo,
    required this.cantidad,
    required this.motivo,
    required this.fecha,
  });

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'producto_id': productoId,
        'producto_desc': productoDesc,
        'tipo': tipo,
        'cantidad': cantidad,
        'motivo': motivo,
        'fecha': fecha.toIso8601String(),
      };

  factory MovimientoStock.fromMap(Map<String, dynamic> m) =>
      MovimientoStock(
        id: m['id'] as int?,
        productoId: m['producto_id'] as int,
        productoDesc: m['producto_desc'] as String? ?? '',
        tipo: m['tipo'] as String? ?? '',
        cantidad: (m['cantidad'] as num?)?.toDouble() ?? 0.0,
        motivo: m['motivo'] as String? ?? '',
        fecha: DateTime.parse(m['fecha'] as String),
      );
}

class ArticuloCarrito {
  final Producto producto;
  double cantidad;

  ArticuloCarrito({
    required this.producto,
    this.cantidad = 1.0,
  });

  double get precioDouble =>
      double.tryParse(producto.minor.replaceAll(',', '.')) ?? 0.0;

  double get subtotal => precioDouble * cantidad;
}

// ─────────────────────────────────────────────
// BASE DE DATOS
// ─────────────────────────────────────────────

class DatabaseService {
  static Database? _db;

  static Future<Database> get db async {
    _db ??= await _initDb();
    return _db!;
  }

  static Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'torreon.db');
    return openDatabase(
  fullPath,
  version: 6,
  onCreate: (db, version) async {
    await db.execute('''
      CREATE TABLE productos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        codigo TEXT,
        barra TEXT,
        desc TEXT,
        marca TEXT,
        mayor TEXT,
        minor TEXT,
        prov TEXT,
        stock INTEGER DEFAULT 0,
        stock_minimo INTEGER DEFAULT 0,
       stock_objetivo INTEGER DEFAULT 0,
       unidad_medida TEXT NOT NULL DEFAULT 'unidad'
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_desc ON productos(desc COLLATE NOCASE)',
    );
    await db.execute('CREATE INDEX idx_barra ON productos(barra)');

    await db.execute('''
      CREATE TABLE movimientos_stock (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        producto_id INTEGER NOT NULL,
        producto_desc TEXT,
        tipo TEXT NOT NULL,
        cantidad INTEGER NOT NULL,
        motivo TEXT,
        fecha TEXT NOT NULL,
        FOREIGN KEY (producto_id) REFERENCES productos(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE listas_compra (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        proveedor TEXT NOT NULL,
        fecha TEXT NOT NULL,
        estado TEXT NOT NULL DEFAULT 'pendiente'
      )
    ''');

    await db.execute('''
      CREATE TABLE items_lista_compra (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lista_id INTEGER NOT NULL,
        producto_id INTEGER,
        producto_desc TEXT NOT NULL,
        proveedor TEXT,
        cantidad INTEGER NOT NULL DEFAULT 0,
        comprado INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (lista_id) REFERENCES listas_compra(id)
      )
    ''');
  },
  onUpgrade: (db, oldVersion, newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        'ALTER TABLE productos ADD COLUMN stock INTEGER DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE productos ADD COLUMN stock_minimo INTEGER DEFAULT 0',
      );

      await db.execute('''
        CREATE TABLE IF NOT EXISTS movimientos_stock (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          producto_id INTEGER NOT NULL,
          producto_desc TEXT,
          tipo TEXT NOT NULL,
          cantidad INTEGER NOT NULL,
          motivo TEXT,
          fecha TEXT NOT NULL,
          FOREIGN KEY (producto_id) REFERENCES productos(id)
        )
      ''');
    }

    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE productos ADD COLUMN stock_objetivo INTEGER DEFAULT 0',
      );
    }

if (oldVersion < 5) {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS listas_compra (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      proveedor TEXT NOT NULL,
      fecha TEXT NOT NULL,
      estado TEXT NOT NULL DEFAULT 'pendiente'
    )
  ''');

  await db.execute('''
    CREATE TABLE IF NOT EXISTS items_lista_compra (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      lista_id INTEGER NOT NULL,
      producto_id INTEGER,
      producto_desc TEXT NOT NULL,
      proveedor TEXT,
      cantidad INTEGER NOT NULL DEFAULT 0,
      comprado INTEGER NOT NULL DEFAULT 0,
      FOREIGN KEY (lista_id) REFERENCES listas_compra(id)
    )
  ''');
}

if (oldVersion < 6) {
  await db.execute(
    "ALTER TABLE productos ADD COLUMN unidad_medida TEXT NOT NULL DEFAULT 'unidad'",
  );
}
  },
);
}

    static Future<List<Producto>> buscar(String query,
      {int limit = 60, int offset = 0}) async {
    final database = await db;

    final soloCodigo = query.startsWith('#');
    final termino = soloCodigo ? query.substring(1).trim() : query.trim();

    if (termino.isEmpty) return [];

    final q = '%$termino%';

    final rows = await database.query(
      'productos',
      where: soloCodigo
          ? 'codigo LIKE ?'
          : 'desc LIKE ? OR barra LIKE ? OR codigo LIKE ? OR marca LIKE ?',
      whereArgs: soloCodigo ? [q] : [q, q, q, q],
      orderBy: 'desc COLLATE NOCASE',
      limit: limit,
      offset: offset,
    );

    return rows.map(Producto.fromMap).toList();
  }

  static Future<int> contar({String? query}) async {
    final database = await db;

    if (query == null || query.isEmpty) {
      final result =
          await database.rawQuery('SELECT COUNT(*) as c FROM productos');
      return result.first['c'] as int;
    }

    final soloCodigo = query.startsWith('#');
    final termino = soloCodigo ? query.substring(1).trim() : query.trim();

    if (termino.isEmpty) return 0;

    final q = '%$termino%';

    final result = soloCodigo
        ? await database.rawQuery(
            'SELECT COUNT(*) as c FROM productos WHERE codigo LIKE ?',
            [q],
          )
        : await database.rawQuery(
            'SELECT COUNT(*) as c FROM productos WHERE desc LIKE ? OR barra LIKE ? OR codigo LIKE ? OR marca LIKE ?',
            [q, q, q, q],
          );

    return result.first['c'] as int;
  }
  

  static Future<Producto?> buscarPorBarra(String barra) async {
    final database = await db;
    final rows = await database.query(
      'productos',
      where: 'barra = ?',
      whereArgs: [barra],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Producto.fromMap(rows.first);
  }

  static Future<String> proximoCodigo() async {
    final database = await db;
    final result = await database.rawQuery(
      "SELECT MAX(CAST(codigo AS INTEGER)) as max_cod FROM productos WHERE codigo != '' AND codigo GLOB '[0-9]*'",
    );
    final maxCod = result.first['max_cod'];
    if (maxCod == null) return '1';
    return ((maxCod as int) + 1).toString();
  }

  static Future<void> insertar(Producto producto) async {
    final database = await db;
    await database.insert('productos', producto.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Map<String, int> _resumenImportacion(
    List<Map<String, dynamic>> existentes,
    List<Producto> productos,
  ) {
    final porCodigo = <String, List<int>>{};
    final porBarra = <String, List<int>>{};
    for (final fila in existentes) {
      final id = fila['id'] as int;
      final codigo = (fila['codigo'] as String? ?? '').trim();
      final barra = (fila['barra'] as String? ?? '').trim();
      if (codigo.isNotEmpty) {
        porCodigo.putIfAbsent(codigo, () => []).add(id);
      }
      if (barra.isNotEmpty) {
        porBarra.putIfAbsent(barra, () => []).add(id);
      }
    }

    final codigosArchivo = <String>{};
    final barrasArchivo = <String>{};
    var nuevos = 0;
    var actualizados = 0;

    for (final producto in productos) {
      final codigo = producto.codigo.trim();
      final barra = producto.barra.trim();
      if (producto.desc.trim().isEmpty ||
          (codigo.isEmpty && barra.isEmpty)) {
        throw Exception(
          'Hay productos sin descripción o sin código identificador.',
        );
      }
      if (codigo.isNotEmpty && !codigosArchivo.add(codigo)) {
        throw Exception('El archivo contiene códigos internos duplicados: $codigo');
      }
      if (barra.isNotEmpty && !barrasArchivo.add(barra)) {
        throw Exception('El archivo contiene códigos de barras duplicados: $barra');
      }

      final idsCodigo = codigo.isEmpty ? <int>[] : (porCodigo[codigo] ?? []);
      final idsBarra = barra.isEmpty ? <int>[] : (porBarra[barra] ?? []);
      if (idsCodigo.length > 1 || idsBarra.length > 1) {
        throw Exception(
          'Hay códigos duplicados en la base de datos. No se modificó nada. Código: $codigo / Barra: $barra',
        );
      }
      if (idsCodigo.isNotEmpty &&
          idsBarra.isNotEmpty &&
          idsCodigo.first != idsBarra.first) {
        throw Exception(
          'El código interno y el de barras apuntan a productos distintos. No se modificó nada.',
        );
      }

      if (idsCodigo.isNotEmpty || idsBarra.isNotEmpty) {
        actualizados++;
      } else {
        nuevos++;
      }
    }

    return {'nuevos': nuevos, 'actualizados': actualizados};
  }

  static Future<Map<String, int>> analizarImportacion(
    List<Producto> productos,
  ) async {
    if (productos.isEmpty) {
      throw Exception('El archivo no contiene productos válidos.');
    }
    final database = await db;
    final existentes = await database.query('productos',
        columns: ['id', 'codigo', 'barra']);
    return _resumenImportacion(existentes, productos);
  }

  static Future<Map<String, int>> importarActualizarLote(
    List<Producto> productos,
  ) async {
    if (productos.isEmpty) {
      throw Exception('El archivo no contiene productos válidos.');
    }
    final database = await db;
    return database.transaction((txn) async {
      final existentes = await txn.query('productos');
      final resumen = _resumenImportacion(existentes, productos);
      final porCodigo = <String, List<Map<String, dynamic>>>{};
      final porBarra = <String, List<Map<String, dynamic>>>{};
      for (final fila in existentes) {
        final codigo = (fila['codigo'] as String? ?? '').trim();
        final barra = (fila['barra'] as String? ?? '').trim();
        if (codigo.isNotEmpty) {
          porCodigo.putIfAbsent(codigo, () => []).add(fila);
        }
        if (barra.isNotEmpty) {
          porBarra.putIfAbsent(barra, () => []).add(fila);
        }
      }

      for (final producto in productos) {
        final codigo = producto.codigo.trim();
        final barra = producto.barra.trim();
        final filaCodigo =
            codigo.isEmpty ? null : (porCodigo[codigo]?.first);
        final filaBarra =
            barra.isEmpty ? null : (porBarra[barra]?.first);
        final existente = filaCodigo ?? filaBarra;

        if (existente != null) {
          final id = existente['id'] as int;
          await txn.update(
            'productos',
            {
              'codigo': codigo.isEmpty
                  ? (existente['codigo'] as String? ?? '')
                  : codigo,
              'barra': barra.isEmpty
                  ? (existente['barra'] as String? ?? '')
                  : barra,
              'desc': producto.desc.trim(),
              'marca': producto.marca.trim(),
              'mayor': producto.mayor,
              'minor': producto.minor,
              'prov': producto.prov.trim(),
              // El stock y su mínimo se conservan durante una actualización.
            },
            where: 'id = ?',
            whereArgs: [id],
          );
        } else {
          await txn.insert('productos', {
            'codigo': codigo,
            'barra': barra,
            'desc': producto.desc.trim(),
            'marca': producto.marca.trim(),
            'mayor': producto.mayor,
            'minor': producto.minor,
            'prov': producto.prov.trim(),
            'stock': producto.stock,
            'stock_minimo': producto.stockMinimo,
            'stock_objetivo': producto.stockObjetivo,
          });
        }
      }
      return resumen;
    });
  }

  static Future<void> actualizar(Producto producto) async {
    final database = await db;
    await database.update(
      'productos',
      producto.toMap(),
      where: 'id = ?',
      whereArgs: [producto.id],
    );
  }

  static Future<void> eliminar(int id) async {
    final database = await db;
    await database.delete('productos', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> eliminarTodos() async {
    final database = await db;
    await database.delete('productos');
  }

  static Future<List<Producto>> todos() async {
    final database = await db;
    final rows = await database.query('productos', orderBy: 'desc COLLATE NOCASE');
    return rows.map(Producto.fromMap).toList();
  }

  static Future<void> ajustarStock(
    int productoId,
    double delta, {
    required String tipo,
    required String motivo,
    required String productoDesc,
  }) async {
    final database = await db;
    await database.transaction((txn) async {
      await txn.rawUpdate(
        'UPDATE productos SET stock = MAX(0, stock + ?) WHERE id = ?',
        [delta, productoId],
      );
      await txn.insert('movimientos_stock', {
        'producto_id': productoId,
        'producto_desc': productoDesc,
        'tipo': tipo,
        'cantidad': delta,
        'motivo': motivo,
        'fecha': DateTime.now().toIso8601String(),
      });
    });
  }

  static Future<void> descontarVenta(List<ArticuloCarrito> items) async {
    final database = await db;
    await database.transaction((txn) async {
      for (final item in items) {
        if (item.producto.id == null) continue;
        await txn.rawUpdate(
          'UPDATE productos SET stock = MAX(0, stock - ?) WHERE id = ?',
          [item.cantidad, item.producto.id],
        );
        await txn.insert('movimientos_stock', {
          'producto_id': item.producto.id,
          'producto_desc': item.producto.desc,
          'tipo': 'venta',
          'cantidad': -item.cantidad,
          'motivo': 'Venta',
          'fecha': DateTime.now().toIso8601String(),
        });
      }
    });
  }

  static Future<List<Producto>> productosConStockBajo() async {
    final database = await db;
    final rows = await database.rawQuery(
      'SELECT * FROM productos WHERE stock_minimo > 0 AND stock <= stock_minimo ORDER BY desc COLLATE NOCASE',
    );
    return rows.map(Producto.fromMap).toList();
  }

  static Future<List<MovimientoStock>> movimientosRecientes({int limit = 100}) async {
    final database = await db;
    final rows = await database.query(
      'movimientos_stock',
      orderBy: 'fecha DESC',
      limit: limit,
    );
    
    return rows.map(MovimientoStock.fromMap).toList();
  }

  // PROVEEDORES PARA LISTAS DE COMPRA
  static Future<List<String>> proveedoresConProductos() async {
    final database = await db;
    final rows = await database.rawQuery('''
      SELECT DISTINCT TRIM(prov) AS proveedor
      FROM productos
      WHERE prov IS NOT NULL AND TRIM(prov) != ''
      ORDER BY proveedor COLLATE NOCASE
    ''');

    return rows.map((r) => r['proveedor'] as String).toList();
  }

  // PRODUCTOS DE UN PROVEEDOR

 // PROVEEDORES CON PRODUCTOS PARA COMPRAR
static Future<List<String>> proveedoresConStockParaComprar() async {
  final database = await db;

  final rows = await database.rawQuery('''
    SELECT TRIM(prov) AS proveedor
    FROM productos
    WHERE prov IS NOT NULL
      AND TRIM(prov) != ''
      AND stock_minimo > 0
      AND stock <= stock_minimo
    ORDER BY proveedor COLLATE NOCASE
  ''');

  final proveedores = <String, String>{};

  for (final row in rows) {
    final nombre = (row['proveedor'] as String).trim();
    final clave = _sinAcentos(nombre);
    proveedores.putIfAbsent(clave, () => nombre);
  }

  final resultado = proveedores.values.toList();
  resultado.sort(
    (a, b) => _sinAcentos(a).compareTo(_sinAcentos(b)),
  );

  return resultado;
}

// PRODUCTOS PARA COMPRAR DE UN PROVEEDOR
static Future<List<Producto>> productosParaComprar(
    String proveedor) async {
  final database = await db;

  final rows = await database.rawQuery('''
    SELECT * FROM productos
    WHERE prov IS NOT NULL
      AND stock_minimo > 0
      AND stock <= stock_minimo
    ORDER BY desc COLLATE NOCASE
  ''');

  final claveProveedor = _sinAcentos(proveedor.trim());

  return rows
      .map(Producto.fromMap)
      .where((producto) =>
          _sinAcentos(producto.prov.toString().trim()) ==
          claveProveedor)
      .toList();
}
// CREAR LISTA
static Future<int> crearListaCompra(String proveedor) async {
  final database = await db;
  return database.insert('listas_compra', {
    'proveedor': proveedor,
    'fecha': DateTime.now().toIso8601String(),
    'estado': 'pendiente',
  });
}

  // AGREGAR PRODUCTO A LA LISTA
  static Future<void> agregarItemListaCompra({
    required int listaId,
    required Producto producto,
    required double cantidad,
  }) async {
    final database = await db;
    await database.insert('items_lista_compra', {
      'lista_id': listaId,
      'producto_id': producto.id,
      'producto_desc': producto.desc,
      'proveedor': producto.prov,
      'cantidad': cantidad,
      'comprado': 0,
    });
  }

  // CONSULTAR PRODUCTOS DE UNA LISTA
static Future<List<Map<String, dynamic>>> obtenerItemsListaCompra(
    int listaId) async {
  final database = await db;

  return database.rawQuery('''
    SELECT
      i.*,
      COALESCE(p.unidad_medida, 'unidad') AS unidad_medida
    FROM items_lista_compra i
    LEFT JOIN productos p ON p.id = i.producto_id
    WHERE i.lista_id = ?
    ORDER BY i.producto_desc COLLATE NOCASE
  ''', [listaId]);
}
  // MODIFICAR CANTIDAD
  static Future<void> actualizarCantidadItemListaCompra(
      int itemId, double cantidad) async {
    final database = await db;
    await database.update(
      'items_lista_compra',
      {'cantidad': cantidad},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  // ELIMINAR PRODUCTO DE LA LISTA
  static Future<void> eliminarItemListaCompra(int itemId) async {
    final database = await db;
    await database.delete(
      'items_lista_compra',
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  // CONSULTAR LISTAS GUARDADAS
  static Future<List<Map<String, dynamic>>> obtenerListasCompra() async {
    final database = await db;
    return database.query(
      'listas_compra',
      orderBy: 'fecha DESC',
    );
  }

}


// ─────────────────────────────────────────────
// IMPORTACIÓN EN ISOLATE
// ─────────────────────────────────────────────

class _ParseArgs {
  final String path;
  final String ext;
  const _ParseArgs(this.path, this.ext);
}

List<Producto> _parsearArchivo(_ParseArgs args) {
  final file = File(args.path);
  final List<Producto> productos = [];

  if (args.ext == 'xlsx') {
    final bytes = file.readAsBytesSync();
    final excel = Excel.decodeBytes(bytes);
    for (final table in excel.tables.keys) {
      final rows = excel.tables[table]!.rows;
      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];
        if (row.length >= 6) {
          // Ignorar filas vacías — la descripción es obligatoria
          final desc = row[2]?.value?.toString().trim() ?? '';
          if (desc.isEmpty) continue;
          // Leer stock y stock mínimo si existen (columnas 8 y 9)
          final stockVal = row.length > 7 ? row[7]?.value : null;
          final stockMinVal = row.length > 8 ? row[8]?.value : null;
          final stockObjVal = row.length > 9 ? row[9]?.value : null;
final stockRaw = double.tryParse(
  stockVal?.toString().replaceAll(',', '.') ?? '',
) ?? 0.0;

final stockMinRaw = double.tryParse(
  stockMinVal?.toString().replaceAll(',', '.') ?? '',
) ?? 0.0;

final stockObjRaw = double.tryParse(
  stockObjVal?.toString().replaceAll(',', '.') ?? '',
) ?? 0.0;
productos.add(Producto(
  codigo: row[0]?.value?.toString() ?? '',
  barra: row[1]?.value?.toString() ?? '',
  desc: desc,
  marca: row[3]?.value?.toString() ?? '',
  mayor: (row[4]?.value?.toString() ?? '0,00').replaceAll('.', ','),
  minor: (row[5]?.value?.toString() ?? '0,00').replaceAll('.', ','),
  prov: row.length > 6 ? row[6]?.value?.toString() ?? '' : '',
  stock: stockRaw,
  stockObjetivo: stockObjRaw,
  stockMinimo: stockMinRaw,
  unidadMedida: row.length > 10
      ? row[10]?.value?.toString() ?? 'unidad'
      : 'unidad',
));
        }
      }
      break;
    }
  } else if (args.ext == 'csv') {
    String input;
    try {
      input = file.readAsStringSync(encoding: utf8);
    } catch (_) {
      input = file.readAsStringSync(encoding: latin1);
    }
    final lineas = input.split('\n');
    for (var i = 1; i < lineas.length; i++) {
      final linea = lineas[i].trim();
      if (linea.isEmpty) continue;
      final campos = linea.split(';');
      if (campos.length >= 6) {
        productos.add(Producto(
          codigo: campos[0].trim(),
          barra: campos[1].trim(),
          desc: campos[2].trim(),
          marca: campos[3].trim(),
          mayor: campos[4].trim().replaceAll('.', ','),
          minor: campos[5].trim().replaceAll('.', ','),
          prov: campos.length > 6 ? campos[6].trim() : '',
        ));
      }
    }
  }

  return productos;
}

// Convierte números dictados en español a cifras antes de guardar.
String _sinAcentos(String texto) => texto
    .toLowerCase()
    .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
    .replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ü', 'u');

const Map<String, int> _digitosHablados = {
  'cero': 0, 'uno': 1, 'un': 1, 'una': 1, 'dos': 2, 'tres': 3,
  'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9,
};

const Map<String, int> _numerosEspanol = {
  'cero': 0, 'un': 1, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3,
  'cuatro': 4, 'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9,
  'diez': 10, 'once': 11, 'doce': 12, 'trece': 13, 'catorce': 14,
  'quince': 15, 'dieciseis': 16, 'diecisiete': 17, 'dieciocho': 18,
  'diecinueve': 19, 'veinte': 20, 'veintiuno': 21, 'veintiun': 21,
  'veintidos': 22, 'veintitres': 23, 'veinticuatro': 24,
  'veinticinco': 25, 'veintiseis': 26, 'veintisiete': 27,
  'veintiocho': 28, 'veintinueve': 29, 'treinta': 30,
  'cuarenta': 40, 'cincuenta': 50, 'sesenta': 60, 'setenta': 70,
  'ochenta': 80, 'noventa': 90, 'cien': 100, 'ciento': 100,
  'doscientos': 200, 'trescientos': 300, 'cuatrocientos': 400,
  'quinientos': 500, 'seiscientos': 600, 'setecientos': 700,
  'ochocientos': 800, 'novecientos': 900,
};

int? _parsearNumeroEnPalabras(String texto) {
  final palabras = _sinAcentos(texto)
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty &&
          !{'pesos', 'peso', 'unidades', 'unidad', 'y'}.contains(p))
      .toList();
  if (palabras.isEmpty) return null;
  var total = 0;
  var grupo = 0;
  for (final palabra in palabras) {
    final directo = int.tryParse(palabra);
    if (directo != null) {
      grupo += directo;
      continue;
    }
    if (palabra == 'mil') {
      total += (grupo == 0 ? 1 : grupo) * 1000;
      grupo = 0;
      continue;
    }
    if (palabra == 'millon' || palabra == 'millones') {
      total += (grupo == 0 ? 1 : grupo) * 1000000;
      grupo = 0;
      continue;
    }
    final valor = _numerosEspanol[palabra];
    if (valor == null) return null;
    grupo += valor;
  }
  return total + grupo;
}

String _normalizarDictado(String texto,
    {bool codigo = false, bool decimal = false}) {
  final limpio = _sinAcentos(texto.trim());
  if (limpio.isEmpty) return texto;

  if (codigo) {
    final tokens = limpio
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (tokens.every((p) =>
        int.tryParse(p) != null || _digitosHablados.containsKey(p))) {
      return tokens.map((p) =>
          _digitosHablados[p]?.toString() ?? p).join();
    }
    return texto;
  }

  final partes = limpio.split(RegExp(r'\s+(?:coma|con|punto)\s+'));
  if (decimal && partes.length == 2) {
    final entero = _parsearNumeroEnPalabras(partes[0]);
    if (entero == null) return texto;
    final fraccionTokens = partes[1]
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    String? fraccion;
    if (fraccionTokens.every((p) =>
        int.tryParse(p) != null || _digitosHablados.containsKey(p))) {
      fraccion = fraccionTokens.map((p) =>
          _digitosHablados[p]?.toString() ?? p).join();
    } else {
      fraccion = _parsearNumeroEnPalabras(partes[1])?.toString();
    }
    if (fraccion == null) return texto;
    return '$entero,${fraccion.padLeft(2, '0')}';
  }

  final numero = _parsearNumeroEnPalabras(limpio);
  if (numero != null) return numero.toString();

  if (decimal) {
    final valor = texto.trim();
    String normalizado;

    if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(valor)) {
      normalizado = valor.replaceAll('.', '');
    } else {
      normalizado = valor.replaceAll('.', '').replaceAll(',', '.');
    }

    final numeroDecimal = double.tryParse(normalizado);
    if (numeroDecimal != null) {
      return numeroDecimal.toString().replaceAll('.', ',');
    }
  }

  return texto;
}

// CONSTANTES
// ─────────────────────────────────────────────

const _kRojo = Color(0xFFB71C1C);
const _kVerde = Colors.green;

// ─────────────────────────────────────────────
// MAIN
// ─────────────────────────────────────────────

void main() {
  runApp(const MaterialApp(
    home: ListaPreciosApp(),
    debugShowCheckedModeBanner: false,
  ));
}

// ─────────────────────────────────────────────
// PANTALLA PRINCIPAL
// ─────────────────────────────────────────────

class ListaPreciosApp extends StatefulWidget {
  const ListaPreciosApp({super.key});

  @override
  State<ListaPreciosApp> createState() => _ListaPreciosAppState();
}

class _ListaPreciosAppState extends State<ListaPreciosApp> {
  List<Producto> _lista = [];
  int _totalCount = 0;
  bool _cargando = false;
  bool _hayMas = true;
  int _offset = 0;
  static const int _pageSize = 60;
  int? _selectedId;
  final List<ArticuloCarrito> _carrito = [];

  final TextEditingController _searchController = TextEditingController();
  String _queryActual = '';
  Timer? _debounce;
  final ScrollController _scrollController = ScrollController();

  // Speech to text
  final SpeechToText _speech = SpeechToText();
  bool _escuchando = false;
  bool _speechDisponible = false;

  @override
  void initState() {
    super.initState();
    _actualizarContador();
    _scrollController.addListener(_onScroll);
    _inicializarSpeech();
  }

  Future<void> _inicializarSpeech() async {
    final disponible = await _speech.initialize(
      onError: (e) => debugPrint('Speech error: $e'),
    );
    if (mounted) setState(() => _speechDisponible = disponible);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _actualizarContador() async {
    final total = await DatabaseService.contar();
    if (mounted) setState(() => _totalCount = total);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        _hayMas &&
        !_cargando) {
      _cargarPagina();
    }
  }

  Future<void> _cargarPagina({bool reset = false}) async {
    if (_cargando) return;
    if (_queryActual.isEmpty) {
      setState(() {
        _lista = [];
        _cargando = false;
        _selectedId = null;
      });
      return;
    }

    setState(() => _cargando = true);

    if (reset) {
      _offset = 0;
      _hayMas = true;
      _selectedId = null;
    }

    final query = _queryActual;
    final nuevos = await DatabaseService.buscar(query, limit: _pageSize, offset: _offset);
    final total = await DatabaseService.contar(query: query);

    setState(() {
      _lista = reset ? nuevos : [..._lista, ...nuevos];
      _totalCount = total;
      _offset += nuevos.length;
      _hayMas = nuevos.length == _pageSize;
      _cargando = false;
    });
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      final trimmed = value.trim();
      setState(() => _queryActual = trimmed);
      if (trimmed.isEmpty) {
        setState(() {
          _lista = [];
          _selectedId = null;
          _hayMas = false;
        });
        _actualizarContador();
      } else {
        _cargarPagina(reset: true);
      }
    });
  }

  Future<void> _escanearEnBusqueda() async {
    final codigo = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const EscanerPage()),
    );
    if (codigo == null || !mounted) return;

    final existente = await DatabaseService.buscarPorBarra(codigo);
    if (!mounted) return;

    if (existente != null) {
      _searchController.text = codigo;
      setState(() => _queryActual = codigo);
      _cargarPagina(reset: true);
    } else {
      _abrirFormulario(barraPrecargada: codigo);
    }
  }

  Future<void> _importarArchivo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (result == null) return;

    final path = result.files.single.path;
    if (path == null || path.isEmpty) {
      _notificar('No se pudo acceder al archivo seleccionado');
      return;
    }
    final ext = (result.files.single.extension ?? '').toLowerCase();

    bool procesandoVisible = false;
    void mostrarProcesando() {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Procesando archivo...'),
            ],
          ),
        ),
      );
      procesandoVisible = true;
    }

    void cerrarProcesando() {
      if (procesandoVisible && mounted) {
        Navigator.of(context).pop();
        procesandoVisible = false;
      }
    }

    try {
      mostrarProcesando();
      final productos = await compute(_parsearArchivo, _ParseArgs(path, ext));
      if (!mounted) return;

      final resumen = await DatabaseService.analizarImportacion(productos);
      cerrarProcesando();
      if (!mounted) return;

      final confirmar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirmar importación'),
          content: Text(
            'Se encontraron ${productos.length} productos.\n\n'
            'Nuevos: ${resumen['nuevos']}\n'
            'A actualizar: ${resumen['actualizados']}\n\n'
            'Los productos que no estén en el archivo se conservarán. '
            'El stock y el historial de los productos existentes se conservarán.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Importar'),
            ),
          ],
        ),
      );
      if (confirmar != true || !mounted) return;

      mostrarProcesando();
      final resultado =
          await DatabaseService.importarActualizarLote(productos);
      cerrarProcesando();
      if (!mounted) return;

      final total = await DatabaseService.contar();
      _searchController.clear();
      setState(() {
        _queryActual = '';
        _lista = [];
        _totalCount = total;
        _selectedId = null;
        _offset = 0;
        _hayMas = true;
        _cargando = false;
      });
      await _cargarPagina(reset: true);
      _notificar(
        'Importación completa: ${resultado['nuevos']} nuevos y '
        '${resultado['actualizados']} actualizados',
      );
    } catch (e, stack) {
      cerrarProcesando();
      debugPrint('ERROR IMPORTACIÓN: $e\n$stack');
      if (mounted) {
        _notificar('No se importó ningún producto: $e');
      }
    }
  }

  Future<void> _compartirExcel() async {
    if (_totalCount == 0) {
      _notificar('No hay productos para exportar');
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Generando Excel...'),
          ],
        ),
      ),
    );

    try {
      final todos = await DatabaseService.todos();
      final excel = Excel.createExcel();
      if (excel.sheets.containsKey('Sheet1')) excel.rename('Sheet1', 'Precios');
      excel.sheets.keys.where((n) => n != 'Precios').toList().forEach(excel.delete);
      final sheet = excel['Precios'];

      sheet.appendRow([
        TextCellValue('CODIGO INTERNO'),
        TextCellValue('CODIGO DE BARRAS'),
        TextCellValue('DESCRIPCION'),
        TextCellValue('MARCA'),
        TextCellValue('MAYOR'),
        TextCellValue('MINOR'),
        TextCellValue('PROVEEDOR'),
        TextCellValue('STOCK'),
        TextCellValue('STOCK OBJETIVO'),
        TextCellValue('STOCK MINIMO'),
        TextCellValue('UNIDAD DE MEDIDA'),
      ]);

      for (final prod in todos) {
        sheet.appendRow([
          TextCellValue(prod.codigo),
          TextCellValue(prod.barra),
          TextCellValue(prod.desc),
          TextCellValue(prod.marca),
          TextCellValue(prod.mayor),
          TextCellValue(prod.minor),
          TextCellValue(prod.prov),
          DoubleCellValue(prod.stock),
DoubleCellValue(prod.stockObjetivo),
DoubleCellValue(prod.stockMinimo),
TextCellValue(prod.unidadMedida),
        ]);
      }

      final bytes = excel.save();
      if (bytes == null) throw Exception('bytes null');

      final directory = await getTemporaryDirectory();
      final fechaNombre = DateTime.now();
      final fechaArchivo =
          '${fechaNombre.day.toString().padLeft(2, '0')}-${fechaNombre.month.toString().padLeft(2, '0')}-${fechaNombre.year}';
      final file = File(
        '${directory.path}/Lista_Precios_Torreon_${fechaArchivo}.xlsx',
      );
      await file.writeAsBytes(bytes, flush: true);

      if (mounted) {
        Navigator.of(context).pop();
        await SharePlus.instance.share(ShareParams(
          files: [XFile(file.path)],
          text: 'Lista de precios El Torreon',
        ));
      }
    } catch (e, stack) {
      debugPrint('ERROR EXCEL: $e\n$stack');
      if (mounted) {
        Navigator.of(context).pop();
        _notificar('Error al generar el Excel');
      }
    }
  }

  Future<void> _eliminarProducto(Producto producto) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar producto'),
        content: Text('¿Eliminás "${producto.desc}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmar == true && producto.id != null) {
      await DatabaseService.eliminar(producto.id!);
      await _cargarPagina(reset: true);
      await _actualizarContador();
    }
  }

  void _agregarAlCarrito(Producto prod) {
    final cantCtrl = TextEditingController(text: '1');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(prod.desc,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('\$${prod.minor}',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.bold, color: _kRojo)),
            if (prod.stock > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Stock disponible: ${prod.stock}',
                    style: TextStyle(
                        fontSize: 13,
                        color: prod.stockBajo ? Colors.orange : Colors.green)),
              ),
            if (prod.sinStock)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('⚠️ Sin stock',
                    style: TextStyle(color: Colors.red, fontSize: 13)),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: cantCtrl,
              keyboardType: const TextInputType.numberWithOptions(
  decimal: true,
),
              autofocus: true,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                labelText: 'Cantidad',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () {
             final cantidad = double.tryParse(
  cantCtrl.text.trim().replaceAll(',', '.'),
) ?? 1.0;
              if (cantidad > 0) {
                setState(() {
                  final index =
                      _carrito.indexWhere((item) => item.producto.id == prod.id);
                  if (index >= 0) {
                    _carrito[index].cantidad += cantidad;
                  } else {
                    _carrito.add(ArticuloCarrito(producto: prod, cantidad: cantidad));
                  }
                  _selectedId = null;
                });
                Navigator.pop(ctx);
                _notificar('${cantidad}x ${prod.desc} agregado');
              }
            },
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Agregar'),
            style: ElevatedButton.styleFrom(
                backgroundColor: _kVerde, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Future<void> _escuchar() async {
    if (!_speechDisponible) {
      _notificar('Micrófono no disponible');
      return;
    }

    if (_escuchando) {
      await _speech.stop();
      setState(() => _escuchando = false);
      return;
    }

    setState(() => _escuchando = true);
    await _speech.listen(
      onResult: (result) {
        final texto = result.recognizedWords;
        _searchController.text = texto;
        _onSearchChanged(texto);
        if (result.finalResult) {
          setState(() => _escuchando = false);
        }
      },
      listenOptions: SpeechListenOptions(
        localeId: 'es_AR',
        listenFor: const Duration(seconds: 10),
        pauseFor: const Duration(seconds: 3),
        cancelOnError: true,
      ),
    );
  }

  // Dicta el valor de un campo del formulario sin modificar el código interno.
  // El usuario puede revisar y corregir el texto antes de guardar.
  Future<void> _dictarCampo(TextEditingController controller,
      {bool codigo = false, bool decimal = false}) async {
    if (!_speechDisponible) {
      _notificar('Micrófono no disponible');
      return;
    }
    if (_escuchando) await _speech.stop();
    if (mounted) setState(() => _escuchando = true);
    try {
      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          final reconocido = result.recognizedWords;
          controller.text = result.finalResult
              ? _normalizarDictado(reconocido,
                  codigo: codigo, decimal: decimal)
              : reconocido;
          controller.selection = TextSelection.collapsed(
            offset: controller.text.length,
          );
          if (result.finalResult) setState(() => _escuchando = false);
        },
        listenOptions: SpeechListenOptions(
          localeId: 'es_AR',
          listenFor: const Duration(seconds: 10),
          pauseFor: const Duration(seconds: 3),
          cancelOnError: true,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _escuchando = false);
        _notificar('No se pudo iniciar el reconocimiento de voz');
      }
    }
  }

  void _notificar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _abrirFormulario({Producto? existente, String? barraPrecargada}) {
    final esNuevo = existente == null;
    String unidadSeleccionada = existente?.unidadMedida ?? 'unidad';
    final controllers = {
      'BARRA': TextEditingController(text: barraPrecargada ?? existente?.barra ?? ''),
      'DESC': TextEditingController(text: existente?.desc ?? ''),
      'MARCA': TextEditingController(text: existente?.marca ?? ''),
      'MAYOR': TextEditingController(text: existente?.mayor ?? ''),
      'MINOR': TextEditingController(text: existente?.minor ?? ''),
      'PROV': TextEditingController(text: existente?.prov ?? ''),
      'STOCK': TextEditingController(
  text: formatearCantidad(existente?.stock ?? 0),
),
'STOCK_MIN': TextEditingController(
  text: formatearCantidad(existente?.stockMinimo ?? 0),
),
'STOCK_OBJ': TextEditingController(
  text: formatearCantidad(existente?.stockObjetivo ?? 0),
),
    };
    final nodes = List.generate(9, (_) => FocusNode());

    final Future<String> codigoFuturo = esNuevo
        ? DatabaseService.proximoCodigo()
        : Future.value(existente.codigo);

    showDialog(
      context: context,
      builder: (ctx) => FutureBuilder<String>(
        future: codigoFuturo,
        builder: (ctx, snapshot) {
          final codigoMostrado = snapshot.data ?? '...';
          return AlertDialog(
            title: Text(esNuevo ? 'Nuevo producto' : 'Editar producto'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: TextField(
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Código interno',
                        border: const OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.grey[100],
                        prefixIcon: const Icon(Icons.tag),
                      ),
                      controller: TextEditingController(text: codigoMostrado),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controllers['BARRA']!,
                            focusNode: nodes[0],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: 'Código de barras',
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: 'Dictar código de barras',
                                icon: const Icon(Icons.mic),
                                onPressed: () => _dictarCampo(controllers['BARRA']!, codigo: true),
                              ),
                            ),
                            onSubmitted: (_) =>
                                FocusScope.of(ctx).requestFocus(nodes[1]),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: _kRojo,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () async {
                              final codigo = await Navigator.push<String>(
                                ctx,
                                MaterialPageRoute(
                                    builder: (_) => const EscanerPage()),
                              );
                              if (codigo != null) {
                                controllers['BARRA']!.text = codigo;
                              }
                            },
                            child: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(Icons.qr_code_scanner,
                                  color: Colors.white, size: 24),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _campoForm(controllers['DESC']!, nodes[1], nodes[2], 'Descripción'),
                  _campoForm(controllers['MARCA']!, nodes[2], nodes[3], 'Marca'),
                  _campoForm(controllers['MAYOR']!, nodes[3], nodes[4], 'Precio mayorista', isNum: true, esDecimal: true),
                  _campoForm(controllers['MINOR']!, nodes[4], nodes[5], 'Precio minorista', isNum: true, esDecimal: true),
                  _campoForm(controllers['PROV']!, nodes[5], nodes[6], 'Proveedor'),
                  DropdownButtonFormField<String>(
  initialValue: unidadSeleccionada,
  decoration: const InputDecoration(
    labelText: 'Unidad de medida',
    border: OutlineInputBorder(),
  ),
  items: const [
    DropdownMenuItem(value: 'unidad', child: Text('Unidad')),
    DropdownMenuItem(value: 'kg', child: Text('Kilogramo (kg)')),
    DropdownMenuItem(value: 'g', child: Text('Gramo (g)')),
    DropdownMenuItem(value: 'litro', child: Text('Litro (L)')),
    DropdownMenuItem(value: 'ml', child: Text('Mililitro (ml)')),
    DropdownMenuItem(value: 'metro', child: Text('Metro (m)')),
    DropdownMenuItem(value: 'cm', child: Text('Centímetro (cm)')),
  ],
  onChanged: (valor) {
    if (valor != null) {
      unidadSeleccionada = valor;
    }
  },
),
const SizedBox(height: 8),
                  _campoForm(controllers['STOCK']!, nodes[6], nodes[7], 'Stock actual', isNum: true),
                 _campoForm(controllers['STOCK_OBJ']!, nodes[8], null, 'Stock objetivo', isNum: true),
                  _campoForm(controllers['STOCK_MIN']!, nodes[7], null, 'Stock mínimo', isNum: true),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  _liberarFormulario(controllers, nodes);
                  Navigator.pop(ctx);
                },
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final mayorStr = controllers['MAYOR']!.text.replaceAll(',', '.');
                  final minorStr = controllers['MINOR']!.text.replaceAll(',', '.');
                  final stockActual = double.tryParse(
  controllers['STOCK']!.text.trim().replaceAll(',', '.'),
);
final stockObjetivo = double.tryParse(
  controllers['STOCK_OBJ']!.text.trim().replaceAll(',', '.'),
);
final stockMinimo = double.tryParse(
  controllers['STOCK_MIN']!.text.trim().replaceAll(',', '.'),
);
                  if (double.tryParse(mayorStr) == null ||
                      double.tryParse(minorStr) == null) {
                    _notificar('Los precios deben ser números válidos. Revisá los valores dictados.');
                    return;
                  }
  if (stockActual == null ||
    stockMinimo == null ||
    stockObjetivo == null ||
    stockActual < 0 ||
    stockMinimo < 0 ||
    stockObjetivo < 0 ||
    (stockObjetivo > 0 && stockObjetivo <= stockMinimo)) {
  _notificar(
    'Revisá los stocks: deben ser números no negativos. '
    'El objetivo debe ser mayor al mínimo o quedar en cero.',
  );
  return;
}

                  final producto = Producto(
                    id: existente?.id,
                    codigo: esNuevo
                        ? await DatabaseService.proximoCodigo()
                        : existente.codigo,
                    barra: controllers['BARRA']!.text.trim(),
                    desc: controllers['DESC']!.text.trim(),
                    marca: controllers['MARCA']!.text.trim(),
                    mayor: controllers['MAYOR']!.text.trim(),
                    minor: controllers['MINOR']!.text.trim(),
                    prov: controllers['PROV']!.text.trim(),
                    stock: stockActual,
                    stockObjetivo: stockObjetivo,
                    stockMinimo: stockMinimo,
                    unidadMedida: unidadSeleccionada,
                  );

                  if (esNuevo) {
                    await DatabaseService.insertar(producto);
                  } else {
                    await DatabaseService.actualizar(producto);
                  }

                  _liberarFormulario(controllers, nodes);
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _cargarPagina(reset: true);
                  await _actualizarContador();
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _liberarFormulario(
      Map<String, TextEditingController> controllers, List<FocusNode> nodes) {
    for (final c in controllers.values) {
      c.dispose();
    }
    for (final n in nodes) {
      n.dispose();
    }
  }

  Widget _campoForm(
    TextEditingController ctrl,
    FocusNode current,
    FocusNode? next,
    String label, {
    bool isNum = false,
    bool esDecimal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: ctrl,
        focusNode: current,
        keyboardType: isNum
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        textInputAction: next != null ? TextInputAction.next : TextInputAction.done,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: 'Dictar $label',
            icon: const Icon(Icons.mic),
            onPressed: () => _dictarCampo(ctrl, decimal: esDecimal),
          ),
        ),
        onSubmitted: (_) {
          if (next != null) FocusScope.of(current.context!).requestFocus(next);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitulo = _queryActual.isEmpty
        ? '$_totalCount productos cargados'
        : '${_lista.length} de $_totalCount resultados';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _kRojo,
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: true,
        title: const Text('El Torreón',
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.white)),
        leading: FutureBuilder<List<Producto>>(
          future: DatabaseService.productosConStockBajo(),
          builder: (ctx, snap) {
            final alertas = snap.data?.length ?? 0;
            return Stack(
              children: [
                Builder(
                  builder: (ctx2) => IconButton(
                    icon: const Icon(Icons.menu, color: Colors.white, size: 28),
                    onPressed: () => Scaffold.of(ctx2).openDrawer(),
                  ),
                ),
                if (alertas > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Colors.orange,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$alertas',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: _kRojo),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('El Torreón',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Menú principal',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),
  
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: _kRojo),
              title: const Text('Nuevo producto'),
              onTap: () {
                Navigator.pop(context);
                _abrirFormulario();
              },
            ),

            ListTile(
              leading: const Icon(Icons.inventory_2, color: _kRojo),
              title: const Text('Control de stock'),
              onTap: () async {
                Navigator.pop(context);
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const StockPage()),
                );
                setState(() {});
              },
            ),
            ListTile(
              leading: const Icon(Icons.shopping_cart_outlined, color: _kRojo),
              title: const Text('Lista de compras'),
              onTap: () async {
                Navigator.pop(context);
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ListaComprasPage(),
                  ),
                );
                setState(() {});
              },
            ),

            const Divider(),
            ListTile(
              leading: const Icon(Icons.share, color: Colors.black54),
              title: const Text('Exportar Excel'),
              onTap: () {
                Navigator.pop(context);
                _compartirExcel();
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_file, color: Colors.black54),
              title: const Text('Importar archivo'),
              onTap: () {
                Navigator.pop(context);
                _importarArchivo();
              },
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      labelText: 'Buscar por descripción, código, marca...',
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      suffixIcon: _queryActual.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                    ),
                    onChanged: _onSearchChanged,
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: _kRojo,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _escanearEnBusqueda,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.qr_code_scanner,
                          color: Colors.white, size: 28),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: _escuchando ? Colors.orange : _kRojo,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _escuchar,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(
                        _escuchando ? Icons.mic : Icons.mic_none,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(subtitulo,
                  style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ),
          ),
          Expanded(
            child: _queryActual.isEmpty && _lista.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.search, size: 64, color: Colors.black12),
                        SizedBox(height: 12),
                        Text('Buscá un producto o escaneá un código',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  )
                : _lista.isEmpty && !_cargando
                    ? const Center(
                        child: Text('Sin resultados',
                            style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                        controller: _scrollController,
                        itemCount: _lista.length + (_hayMas ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _lista.length) {
                            return const Padding(
                              padding: EdgeInsets.all(16),
                              child: Center(child: CircularProgressIndicator()),
                            );
                          }
                          final prod = _lista[index];
                          final isSelected = _selectedId == prod.id;
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            color: isSelected ? Colors.red[50] : null,
                            child: ListTile(
                              onTap: () => setState(() {
                                _selectedId = isSelected ? null : prod.id;
                              }),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(prod.desc,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15)),
                                  ),
                                  if (prod.sinStock)
                                    _badge('SIN STOCK', Colors.red)
                                  else if (prod.stockBajo)
                                    _badge('Stock: ${prod.stock}', Colors.orange),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('\$${prod.minor}',
                                      style: const TextStyle(
                                          color: Colors.red,
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold)),
                                  Text('Mayor: \$${prod.mayor}  |  ${prod.marca}',
                                      style: const TextStyle(
                                          color: Colors.black54, fontSize: 12)),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: isSelected
                                  ? Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.add_shopping_cart,
                                              color: Colors.green),
                                          onPressed: () => _agregarAlCarrito(prod),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.edit,
                                              color: Colors.blue),
                                          onPressed: () =>
                                              _abrirFormulario(existente: prod),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete,
                                              color: Colors.red),
                                          onPressed: () => _eliminarProducto(prod),
                                        ),
                                      ],
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: _carrito.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CarritoPage(
                            carrito: _carrito,
                            onUpdate: () => setState(() {}),
                            onNuevaCompra: () => setState(() {
                              _carrito.clear();
                              _queryActual = '';
                              _lista = [];
                              _searchController.clear();
                            }),
                          ))),
              label: Text('${_carrito.length} items'),
              icon: const Icon(Icons.shopping_cart),
              backgroundColor: _kVerde,
            )
          : null,
    );
  }

  Widget _badge(String texto, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(texto,
          style: TextStyle(
              fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }
}

// ─────────────────────────────────────────────
// PANTALLA CARRITO
// ─────────────────────────────────────────────

class CarritoPage extends StatefulWidget {
  final List<ArticuloCarrito> carrito;
  final VoidCallback onUpdate;
  final VoidCallback onNuevaCompra;

  const CarritoPage({
    super.key,
    required this.carrito,
    required this.onUpdate,
    required this.onNuevaCompra,
  });

  @override
  State<CarritoPage> createState() => _CarritoPageState();
}

class _CarritoPageState extends State<CarritoPage> {
  double get total =>
      widget.carrito.fold(0, (sum, item) => sum + item.subtotal);

  void _compartirCompra() {
    String m = "🛍️ *Compra El Torreón*\n\n";
    for (final item in widget.carrito) {
      m += "• ${item.cantidad}x ${item.producto.desc} (\$${item.producto.minor}) -> *\$${item.subtotal.toStringAsFixed(2).replaceAll('.', ',')}*\n";
    }
    m += "\n💰 *TOTAL: \$${total.toStringAsFixed(2).replaceAll('.', ',')}*";
    SharePlus.instance.share(ShareParams(text: m));
  }

  Future<void> _finalizarCompra() async {
    // Chequear stock insuficiente
    final sinStockSuf = widget.carrito
        .where((i) => i.producto.stock < i.cantidad)
        .toList();

    bool descontar = true;

    if (sinStockSuf.isNotEmpty && mounted) {
      final lista = sinStockSuf
          .map((i) => '• ${i.producto.desc}: pedido ${i.cantidad}, stock ${i.producto.stock}')
          .join('\n');

      final respuesta = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Stock insuficiente'),
          content: Text(
              'Los siguientes productos no tienen stock suficiente:\n\n$lista\n\n¿Descontás igual?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No descontar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: _kRojo, foregroundColor: Colors.white),
              child: const Text('Descontar igual'),
            ),
          ],
        ),
      );
      descontar = respuesta ?? false;
    }

    if (descontar) {
      await DatabaseService.descontarVenta(widget.carrito);
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finalizar Compra'),
        content: const Text('¿Qué querés hacer con la compra?'),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _compartirCompra();
              },
              icon: const Icon(Icons.share),
              label: const Text('Compartir compra'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: _kVerde, foregroundColor: Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onNuevaCompra();
                Navigator.pop(context);
              },
              icon: const Icon(Icons.shopping_cart_checkout),
              label: const Text('Nueva compra'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: _kRojo, foregroundColor: Colors.white),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Carrito', style: TextStyle(color: Colors.white)),
        backgroundColor: _kVerde,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: widget.carrito.length,
              itemBuilder: (ctx, i) {
                final item = widget.carrito[i];
                return ListTile(
                  title: Text(item.producto.desc,
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      '\$${item.producto.minor} x ${item.cantidad} = \$${item.subtotal.toStringAsFixed(2).replaceAll('.', ',')}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                          icon: const Icon(Icons.remove_circle_outline,
                              color: Colors.red),
                          onPressed: () {
                            setState(() {
                              if (item.cantidad > 1) {
                                item.cantidad--;
                              } else {
                                widget.carrito.removeAt(i);
                              }
                            });
                            widget.onUpdate();
                          }),
                      Text('${item.cantidad}',
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      IconButton(
                          icon: const Icon(Icons.add_circle_outline,
                              color: Colors.green),
                          onPressed: () {
                            setState(() => item.cantidad++);
                            widget.onUpdate();
                          }),
                    ],
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                      color: Colors.black12, blurRadius: 10, spreadRadius: 2)
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TOTAL',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.bold)),
                      Text(
                          '\$${total.toStringAsFixed(2).replaceAll('.', ',')}',
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.green)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed:
                          widget.carrito.isEmpty ? null : _finalizarCompra,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('FINALIZAR COMPRA',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: _kRojo,
                          foregroundColor: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
// PANTALLA STOCK
// ─────────────────────────────────────────────

class StockPage extends StatefulWidget {
  const StockPage({super.key});

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Producto> _todos = [];
  List<Producto> _alertas = [];
  List<MovimientoStock> _movimientos = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _cargarDatos();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cargarDatos() async {
    setState(() => _cargando = true);
    final todos = await DatabaseService.todos();
    final alertas = await DatabaseService.productosConStockBajo();
    final movs = await DatabaseService.movimientosRecientes();
    setState(() {
      _todos = todos;
      _alertas = alertas;
      _movimientos = movs;
      _cargando = false;
    });
  }

  Future<void> _registrarEntrada(Producto prod) async {
    final cantCtrl = TextEditingController(text: '1');
    final motivoCtrl = TextEditingController(text: 'Compra a proveedor');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Entrada: ${prod.desc}',
            style: const TextStyle(fontSize: 14)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Stock actual: ${prod.stock}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(
              controller: cantCtrl,
              keyboardType: const TextInputType.numberWithOptions(
  decimal: true,
),
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: 'Cantidad a ingresar',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: motivoCtrl,
              decoration: const InputDecoration(
                  labelText: 'Motivo', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton.icon(
            onPressed: () async {
              final cantidad = double.tryParse(
  cantCtrl.text.trim().replaceAll(',', '.'),
) ?? 0.0;
              if (cantidad > 0 && prod.id != null) {
                await DatabaseService.ajustarStock(
                  prod.id!,
                  cantidad,
                  tipo: 'entrada',
                  motivo: motivoCtrl.text,
                  productoDesc: prod.desc,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _cargarDatos();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Ingresar'),
            style: ElevatedButton.styleFrom(
                backgroundColor: _kVerde, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Future<void> _registrarAjuste(Producto prod) async {
    final cantCtrl = TextEditingController(
  text: formatearCantidad(prod.stock),
);
    final motivoCtrl = TextEditingController(text: 'Ajuste de inventario');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ajuste: ${prod.desc}',
            style: const TextStyle(fontSize: 14)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Stock actual: ${prod.stock}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(
              controller: cantCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: 'Nuevo stock total',
                  border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: motivoCtrl,
              decoration: const InputDecoration(
                  labelText: 'Motivo', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton.icon(
            onPressed: () async {
              final nuevoStock = double.tryParse(
  cantCtrl.text.trim().replaceAll(',', '.'),
) ?? 0.0;
              if (prod.id != null) {
                final delta = nuevoStock - prod.stock;
                await DatabaseService.ajustarStock(
                  prod.id!,
                  delta,
                  tipo: 'ajuste',
                  motivo: motivoCtrl.text,
                  productoDesc: prod.desc,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _cargarDatos();
              }
            },
            icon: const Icon(Icons.tune),
            label: const Text('Ajustar'),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildItemStock(Producto prod) {
    Color stockColor;
    if (prod.sinStock) {
      stockColor = Colors.red;
    } else if (prod.stockBajo) {
      stockColor = Colors.orange;
    } else {
      stockColor = Colors.green;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            // Info del producto
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(prod.desc,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text('${prod.marca}  |  Mínimo: ${prod.stockMinimo}',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54)),
                ],
              ),
            ),
            // Stock actual
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${prod.stock}',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: stockColor),
                ),
                const Text('unid.', style: TextStyle(fontSize: 10)),
              ],
            ),
            const SizedBox(width: 4),
            // Botón entrada
            IconButton(
              icon: const Icon(Icons.add_circle, color: Colors.green, size: 28),
              tooltip: 'Entrada',
              onPressed: () => _registrarEntrada(prod),
            ),
            // Botón ajuste
            IconButton(
              icon: const Icon(Icons.tune, color: Colors.orange, size: 24),
              tooltip: 'Ajuste',
              onPressed: () => _registrarAjuste(prod),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMovimiento(MovimientoStock mov) {
    IconData icon;
    Color color;
    switch (mov.tipo) {
      case 'entrada':
        icon = Icons.arrow_downward;
        color = Colors.green;
        break;
      case 'venta':
        icon = Icons.arrow_upward;
        color = Colors.red;
        break;
      default:
        icon = Icons.tune;
        color = Colors.orange;
    }

    final fecha =
        '${mov.fecha.day.toString().padLeft(2, '0')}/${mov.fecha.month.toString().padLeft(2, '0')}/${mov.fecha.year} '
        '${mov.fecha.hour.toString().padLeft(2, '0')}:${mov.fecha.minute.toString().padLeft(2, '0')}';

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(mov.productoDesc,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      subtitle: Text('${mov.motivo}  •  $fecha',
          style: const TextStyle(fontSize: 11)),
      trailing: Text(
        '${mov.cantidad > 0 ? '+' : ''}${mov.cantidad}',
        style:
            TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title:
            const Text('Control de Stock', style: TextStyle(color: Colors.white)),
        backgroundColor: _kRojo,
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: [
            const Tab(icon: Icon(Icons.inventory_2), text: 'Todo'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.warning_amber, size: 18),
                  const SizedBox(width: 4),
                  Text('Alertas (${_alertas.length})'),
                ],
              ),
            ),
            const Tab(icon: Icon(Icons.history), text: 'Historial'),
            const Tab(
  icon: Icon(Icons.shopping_bag),
  text: 'Compras guardadas',
),
          ],
        ),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
    controller: _tabController,
    children: [
                RefreshIndicator(
                  onRefresh: _cargarDatos,
                  child: ListView.builder(
                    itemCount: _todos.length,
                    itemBuilder: (_, i) => _buildItemStock(_todos[i]),
                  ),
                ),
                _alertas.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle,
                                size: 64, color: Colors.green),
                            SizedBox(height: 12),
                            Text('¡Todo el stock está OK!',
                                style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _cargarDatos,
                        child: ListView.builder(
                          itemCount: _alertas.length,
                          itemBuilder: (_, i) => _buildItemStock(_alertas[i]),
                        ),
                      ),
                _movimientos.isEmpty
                    ? const Center(
                        child: Text('Sin movimientos registrados',
                            style: TextStyle(color: Colors.grey)))
                    : ListView.builder(
                        itemCount: _movimientos.length,
                        itemBuilder: (_, i) =>
                            _buildMovimiento(_movimientos[i]),
                      ),
                      const HistorialComprasPage(embebido: true),
              ],
            ),
    );
  }
}


class ListaComprasPage extends StatefulWidget {
  const ListaComprasPage({super.key});

  @override
  State<ListaComprasPage> createState() => _ListaComprasPageState();
}

class _ListaComprasPageState extends State<ListaComprasPage> {
  late Future<List<String>> _proveedoresFuture;
  Future<List<Producto>>? _productosFuture;

  String? _proveedorSeleccionado;
  final Set<int> _seleccionados = {};
final Map<int, double> _cantidades = {};

final Map<int, Producto> _productosAgregados = {};
final Map<int, double> _cantidadesAgregadas = {};
final Map<int, TextEditingController> _controladoresCantidad = {};

bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _proveedoresFuture =
        DatabaseService.proveedoresConStockParaComprar();
  }

 void _seleccionarProveedor(String? proveedor) {
  if (proveedor == null) return;

  if (_productosAgregados.isNotEmpty &&
      proveedor != _proveedorSeleccionado) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Guardá la lista actual antes de cambiar de proveedor.',
        ),
      ),
    );
    return;
  }

  setState(() {
    _proveedorSeleccionado = proveedor;
    _seleccionados.clear();
    _cantidades.clear();
    _productosFuture =
        DatabaseService.productosParaComprar(proveedor);
  });
}

 double _cantidadSugerida(Producto producto) {
  if (producto.stockObjetivo > 0) {
    final sugerida = producto.stockObjetivo - producto.stock;
    return sugerida > 0 ? sugerida : 1.0;
  }
  return 1.0;
}
TextEditingController _controladorCantidad(
  int id,
  Producto producto,
) {
  return _controladoresCantidad.putIfAbsent(
    id,
    () => TextEditingController(
      text: formatearCantidad(
        _cantidades[id] ?? _cantidadSugerida(producto),
      ),
    ),
  );
}
 
 void _agregarALista() {
  if (_seleccionados.isEmpty) return;

  final productosFuture = _productosFuture;
  if (productosFuture == null) return;

  productosFuture.then((productos) {
    if (!mounted) return;

    setState(() {
      for (final producto in productos) {
        final id = producto.id;

        if (id == null || !_seleccionados.contains(id)) {
          continue;
        }

       final cantidad = double.tryParse(
  (_controladoresCantidad[id]?.text ??
          formatearCantidad(_cantidades[id] ?? 1.0))
      .trim()
      .replaceAll(',', '.'),
) ?? 0.0;

        if (cantidad <= 0) continue;

        _productosAgregados[id] = producto;
        _cantidadesAgregadas[id] =
            (_cantidadesAgregadas[id] ?? 0) + cantidad;

        _controladoresCantidad.remove(id)?.dispose();
      }

      _seleccionados.clear();
      _cantidades.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Productos agregados a la lista'),
      ),
    );
  });
}
Future<void> _guardarLista() async {
  if (_proveedorSeleccionado == null ||
      _productosAgregados.isEmpty) {
    return;
  }

  final proveedor = _proveedorSeleccionado!;

  setState(() => _guardando = true);

  try {
    final listaId =
        await DatabaseService.crearListaCompra(proveedor);

    for (final entry in _productosAgregados.entries) {
      await DatabaseService.agregarItemListaCompra(
        listaId: listaId,
        producto: entry.value,
        cantidad: _cantidadesAgregadas[entry.key] ?? 1.0,
      );
    }

    if (!mounted) return;

    setState(() {
      _productosAgregados.clear();
      _cantidadesAgregadas.clear();
      _seleccionados.clear();
      _cantidades.clear();

      for (final controller in _controladoresCantidad.values) {
        controller.dispose();
      }
      _controladoresCantidad.clear();
    });

    final compartir = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lista guardada'),
        content: const Text(
          '¿Querés generar y compartir el PDF de esta lista?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ahora no'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Compartir PDF'),
          ),
        ],
      ),
    );

    if (compartir == true && mounted) {
      await _compartirPdf(listaId, proveedor);
    }
  } catch (e, stack) {
    debugPrint('ERROR AL GUARDAR LISTA: $e\n$stack');

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Error al guardar la lista: $e')),
    );
  } finally {
    if (mounted) {
      setState(() => _guardando = false);
    }
  }
}


  Future<void> _compartirPdf(int listaId, String proveedor) async {
    try {
      final items =
          await DatabaseService.obtenerItemsListaCompra(listaId);

      if (!mounted) return;

      if (items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La lista no tiene productos')),
        );
        return;
      }

      final ahora = DateTime.now();
      final fecha =
          '${ahora.day.toString().padLeft(2, '0')}/'
          '${ahora.month.toString().padLeft(2, '0')}/'
          '${ahora.year}';

      final pdf = pw.Document();

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'EL TORREÓN',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'LISTA DE COMPRAS',
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 12),
                pw.Text('Proveedor: $proveedor'),
                pw.Text('Fecha: $fecha'),
                pw.SizedBox(height: 20),
               pw.TableHelper.fromTextArray(
  headers: ['PRODUCTO', 'CANTIDAD'],
  data: items.map((item) {
    final cantidad = formatearCantidad(
      (item['cantidad'] as num?)?.toDouble() ??
          double.tryParse(
            item['cantidad']?.toString().replaceAll(',', '.') ?? '',
          ) ??
          0.0,
    );

    final unidad =
        item['unidad_medida']?.toString() ?? 'unidad';

    return [
      item['producto_desc']?.toString() ?? '',
      '$cantidad $unidad',
    ];
  }).toList(),
),
              ],
            );
          },
        ),
      );

      final bytes = await pdf.save();
      final directory = await getTemporaryDirectory();
      final fechaNombre = DateTime.now();
      final fechaArchivo =
          '${fechaNombre.day.toString().padLeft(2, '0')}-${fechaNombre.month.toString().padLeft(2, '0')}-${fechaNombre.year}';
      final file = File(
        '${directory.path}/Lista_Compra_Torreon_${fechaArchivo}.pdf',
      );

      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Lista de compras - $proveedor',
        ),
      );
    } catch (e, stack) {
      debugPrint('ERROR PDF: $e\n$stack');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error al generar el PDF')),
      );
    }
  }

@override
void dispose() {
  for (final controller in _controladoresCantidad.values) {
    controller.dispose();
  }
  super.dispose();
}
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lista de compras'),
        backgroundColor: _kRojo,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
  child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '1. Seleccionar proveedor',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),

            FutureBuilder<List<String>>(
              future: _proveedoresFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                if (snapshot.hasError) {
                  return Text('Error al cargar proveedores: ${snapshot.error}');
                }

                final proveedores = snapshot.data ?? [];

                if (proveedores.isEmpty) {
                  return const Text(
                    'No hay proveedores con productos pendientes de reposición.',
                  );
                }

                return DropdownButtonFormField<String>(
                  initialValue: _proveedorSeleccionado,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Proveedor',
                  ),
                  hint: const Text('Elegir proveedor'),
                  items: proveedores.map((proveedor) {
                    return DropdownMenuItem(
                      value: proveedor,
                      child: Text(proveedor),
                    );
                  }).toList(),
                  onChanged: _seleccionarProveedor,
                );
              },
            ),

            const SizedBox(height: 22),

            if (_proveedorSeleccionado != null) ...[
  SizedBox(
    width: double.infinity,
    child: ElevatedButton.icon(
      onPressed: _guardando || _productosAgregados.isEmpty
          ? null
          : _guardarLista,
      icon: const Icon(Icons.save),
      label: Text(
        _guardando
            ? 'Guardando...'
            : 'GUARDAR LA LISTA (${_productosAgregados.length})',
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14),
      ),
    ),
  ),

  const SizedBox(height: 16),

if (_productosAgregados.isNotEmpty) ...[
  Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PRODUCTOS AGREGADOS',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          ..._productosAgregados.entries.map((entry) {
            final cantidad =
                _cantidadesAgregadas[entry.key] ?? 0;

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(child: Text(entry.value.desc)),
                  Text(
                    '${formatearCantidad(cantidad)} ${entry.value.unidadMedida}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    ),
  ),
  const SizedBox(height: 12),
],

const Text(
  '2. Elegir productos para comprar',
  style: TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.bold,
  ),
),
const SizedBox(height: 8),

              Expanded(
                child: FutureBuilder<List<Producto>>(
                  future: _productosFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    if (snapshot.hasError) {
                      return Text('Error al cargar productos: ${snapshot.error}');
                    }

                    final productos = snapshot.data ?? [];

                    if (productos.isEmpty) {
                      return const Center(
                        child: Text(
                          'Este proveedor no tiene productos pendientes.',
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: productos.length,
                      itemBuilder: (context, index) {
                        final producto = productos[index];
                        final id = producto.id;

                        if (id == null) {
                          return const SizedBox.shrink();
                        }

                        final seleccionado =
                            _seleccionados.contains(id);

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 8,
                            ),
                            child: Column(
                              children: [
                                CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  value: seleccionado,
                                  title: Text(
                                    producto.desc,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
  'Stock: ${formatearCantidad(producto.stock)}  |  '
  'Mínimo: ${formatearCantidad(producto.stockMinimo)}  |  '
  'Objetivo: ${formatearCantidad(producto.stockObjetivo)}',
),
                                  onChanged: (valor) {
                                    setState(() {
                                      if (valor == true) {
                                        _seleccionados.add(id);
                                        _cantidades[id] =
                                            _cantidadSugerida(producto);
                                      } else {
                                        _seleccionados.remove(id);
                                        _cantidades.remove(id);
                                      }
                                    });
                                  },
                                ),

                                if (seleccionado)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 12,
                                      right: 12,
                                      bottom: 8,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.end,
                                      children: [
                                        const Text('Cantidad a comprar:'),
                                        const SizedBox(width: 12),
                                        SizedBox(
                                          width: 85,
                                          child: TextFormField(
                                            key: ValueKey(
                                              'cantidad_$id',
                                            ),
                                            controller: _controladorCantidad(id, producto),
                                            keyboardType:
                                                TextInputType.number,
                                            textAlign: TextAlign.center,
                                            decoration:
                                                const InputDecoration(
                                              border: OutlineInputBorder(),
                                              isDense: true,
                                            ),
                                           onChanged: (valor) {
  final cantidad = double.tryParse(
    valor.trim().replaceAll(',', '.'),
  );

  if (cantidad != null && cantidad > 0) {
    _cantidades[id] = cantidad;
  }
},
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),

 const SizedBox(height: 12),

SizedBox(
  width: double.infinity,
  child: ElevatedButton.icon(
    onPressed: _seleccionados.isEmpty || _guardando
        ? null
        : _agregarALista,
    icon: const Icon(Icons.add_shopping_cart),
    label: Text(
      'AGREGAR A LA LISTA (${_seleccionados.length})',
    ),
    style: ElevatedButton.styleFrom(
      backgroundColor: _kRojo,
      foregroundColor: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 14),
    ),
  ),
),

], // Cierra el if del proveedor
], // Cierra children de Column
), // Cierra Column
), // Cierra Padding
), // Cierra SafeArea
); // Cierra Scaffold
} // Cierra build
} // Cierra _ListaComprasPageState

class HistorialComprasPage extends StatefulWidget {
  final bool embebido;

  const HistorialComprasPage({
    super.key,
    this.embebido = false,
  });

  @override
  State<HistorialComprasPage> createState() =>
      _HistorialComprasPageState();
}

class _HistorialComprasPageState extends State<HistorialComprasPage> {
  late Future<List<Map<String, dynamic>>> _listasFuture;
Future<void> _compartirPdfHistorial(
  Map<String, dynamic> lista,
) async {
  try {
    final id = lista['id'] as int;
    final proveedor = lista['proveedor'].toString();
    final items = await DatabaseService.obtenerItemsListaCompra(id);

    if (!mounted) return;

    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La lista no tiene productos')),
      );
      return;
    }

    final fechaOriginal = DateTime.tryParse(
      lista['fecha'].toString(),
    );

    final fecha = fechaOriginal == null
        ? lista['fecha'].toString()
        : '${fechaOriginal.day.toString().padLeft(2, '0')}/'
            '${fechaOriginal.month.toString().padLeft(2, '0')}/'
            '${fechaOriginal.year}';

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'EL TORREÓN',
              style: pw.TextStyle(
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 8),
            pw.Text(
              'LISTA DE COMPRAS',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Proveedor: $proveedor'),
            pw.Text('Fecha: $fecha'),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headers: ['PRODUCTO', 'CANTIDAD'],
            data: items.map((item) {
  final cantidad = formatearCantidad(
    (item['cantidad'] as num?)?.toDouble() ??
        double.tryParse(
          item['cantidad']?.toString().replaceAll(',', '.') ?? '',
        ) ??
        0.0,
  );

  final unidad = item['unidad_medida']?.toString() ?? 'unidad';

  return [
    item['producto_desc']?.toString() ?? '',
    '$cantidad $unidad',
  ];
}).toList(),
            ),
          ],
        ),
      ),
    );

    final bytes = await pdf.save();
    final directory = await getTemporaryDirectory();
    final fechaNombre = DateTime.now();
    final fechaArchivo =
        '${fechaNombre.day.toString().padLeft(2, '0')}-${fechaNombre.month.toString().padLeft(2, '0')}-${fechaNombre.year}';
    final file = File(
      '${directory.path}/Lista_Compra_Torreon_${fechaArchivo}.pdf',
    );

    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Lista de compras - $proveedor',
      ),
    );
  } catch (e, stack) {
    debugPrint('ERROR PDF HISTORIAL: $e\n$stack');

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Error al generar el PDF')),
    );
  }
}

  @override
  void initState() {
    super.initState();
    _cargarListas();
  }

  void _cargarListas() {
    _listasFuture = DatabaseService.obtenerListasCompra();
  }

  String _formatearFecha(dynamic valor) {
    final fecha = DateTime.tryParse(valor.toString());
    if (fecha == null) return valor.toString();

    return '${fecha.day.toString().padLeft(2, '0')}/'
        '${fecha.month.toString().padLeft(2, '0')}/'
        '${fecha.year}';
  }

  Future<void> _verDetalle(Map<String, dynamic> lista) async {
    final id = lista['id'] as int;
    final items =
        await DatabaseService.obtenerItemsListaCompra(id);

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          lista['proveedor'].toString(),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: items.isEmpty
              ? const Text('Esta lista no tiene productos.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item['producto_desc'].toString()),
                   trailing: Text(
  'x ${formatearCantidad(
    (item['cantidad'] as num?)?.toDouble() ??
        double.tryParse(
          item['cantidad']?.toString().replaceAll(',', '.') ?? '',
        ) ??
        0.0,
  )} ${item['unidad_medida']?.toString() ?? 'unidad'}',
  style: const TextStyle(
    fontWeight: FontWeight.bold,
  ),
),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
  appBar: widget.embebido
      ? null
      : AppBar(
          title: const Text('Historial de compras'),
          backgroundColor: _kRojo,
          foregroundColor: Colors.white,
        ),
  body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _listasFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Text('Error: ${snapshot.error}'),
            );
          }

          final listas = snapshot.data ?? [];

          if (listas.isEmpty) {
            return const Center(
              child: Text('Todavía no hay listas de compras guardadas.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: listas.length,
            itemBuilder: (context, index) {
              final lista = listas[index];

              return Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.receipt_long,
                    color: _kRojo,
                  ),
                  title: Text(
                    lista['proveedor'].toString(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    'Fecha: ${_formatearFecha(lista['fecha'])}',
                  ),
                  trailing: Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    IconButton(
      tooltip: 'Compartir PDF',
      icon: const Icon(Icons.picture_as_pdf, color: _kRojo),
      onPressed: () => _compartirPdfHistorial(lista),
    ),
    const Icon(Icons.chevron_right),
  ],
),
                  onTap: () => _verDetalle(lista),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


// ─────────────────────────────────────────────
// ESCANER
// ─────────────────────────────────────────────

class EscanerPage extends StatefulWidget {
  const EscanerPage({super.key});

  @override
  State<EscanerPage> createState() => _EscanerPageState();
}

class _EscanerPageState extends State<EscanerPage> {
  final MobileScannerController _controller = MobileScannerController();
  bool _detectado = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
     
appBar: AppBar(
  title: const Text('Lista de compras'),
  backgroundColor: _kRojo,
  foregroundColor: Colors.white,
  actions: [
    IconButton(
      tooltip: 'Historial de compras',
      icon: const Icon(Icons.history),
      onPressed: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const HistorialComprasPage(),
          ),
        );
      },
    ),
  ],
),

      body: MobileScanner(
        controller: _controller,
        onDetect: (capture) async {
          if (_detectado) return;
          final barcodes = capture.barcodes;
          if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
            _detectado = true;
            final nav = Navigator.of(context);
            await _controller.stop();
            nav.pop(barcodes.first.rawValue);
          }
        },
      ),
    );
  }
}
// ─────────────────────────────────────────────
// CONSTANTES
// ─────────────────────────────────────────────
