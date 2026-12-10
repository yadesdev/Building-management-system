import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:csv/csv.dart';
import 'package:xml/xml.dart';

import '../models/room.dart';

class ImportedRoom {
  final String name;
  final String block;
  final String floor;
  final double? area;
  final double? rent;
  final String notes;
  final String? tenantName;
  final String? tenantPhone;
  final String? tenantAlternatePhone;
  final String? tenantEmail;

  const ImportedRoom({
    required this.name,
    this.block = '',
    this.floor = '',
    this.area,
    this.rent,
    this.notes = '',
    this.tenantName,
    this.tenantPhone,
    this.tenantAlternatePhone,
    this.tenantEmail,
  });
}

class SpreadsheetService {
  static Future<List<ImportedRoom>> readFile(
    String path,
    Uint8List bytes,
  ) async {
    final lower = path.toLowerCase();
    final rows = lower.endsWith('.xlsx') ? _readXlsx(bytes) : _readCsv(bytes);

    if (rows.isEmpty) return const [];

    final headers = rows.first
        .map((value) => value.trim().toLowerCase())
        .toList();

    int findHeader(List<String> aliases) {
      for (var i = 0; i < headers.length; i++) {
        if (aliases.contains(headers[i])) return i;
      }
      return -1;
    }

    final nameIndex = findHeader([
      'name',
      'room',
      'room name',
      'room_name',
      'room code',
      'room number',
      'room no',
      'room no.',
      'office',
      'office name',
      'office code',
      'office number',
      'office no',
      'office no.',
      'space',
    ]);
    if (nameIndex < 0) {
      throw const FormatException(
        'The spreadsheet needs a Name or Room Name column.',
      );
    }

    final blockIndex = findHeader(['block']);
    final floorIndex = findHeader(['floor']);
    final areaIndex = findHeader([
      'area',
      'area m2',
      'area m²',
      'area (m2)',
      'area (m²)',
    ]);
    final rentIndex = findHeader(['rent', 'monthly rent', 'monthly_rent']);
    final notesIndex = findHeader(['notes', 'room notes', 'office notes']);
    final tenantIndex = findHeader([
      'tenant name',
      'tenant',
      'customer name',
      'customer',
      'rental customer',
      'rental customer name',
    ]);

    final phoneIndex = findHeader([
      'tenant phone',
      'customer phone',
      'phone',
      'phone number',
    ]);
    final alternatePhoneIndex = findHeader([
      'alternate phone',
      'backup phone',
      'secondary phone',
    ]);
    final emailIndex = findHeader(['tenant email', 'customer email', 'email']);

    final imported = <ImportedRoom>[];
    for (var rowIndex = 1; rowIndex < rows.length; rowIndex++) {
      final row = rows[rowIndex];
      String valueAt(int index) =>
          index >= 0 && index < row.length ? row[index].trim() : '';

      String? optionalAt(int index) {
        final value = valueAt(index);
        return value.isEmpty ? null : value;
      }

      final name = valueAt(nameIndex);
      final tenantName = optionalAt(tenantIndex);
      if (name.isEmpty) continue;

      final area = _readNumber(valueAt(areaIndex));
      final rent = _readNumber(valueAt(rentIndex));

      imported.add(
        ImportedRoom(
          name: name,
          block: valueAt(blockIndex),
          floor: valueAt(floorIndex),
          area: area == 0 ? null : area,
          rent: rent,
          notes: valueAt(notesIndex),
          tenantName: tenantName,
          tenantPhone: optionalAt(phoneIndex),
          tenantAlternatePhone: optionalAt(alternatePhoneIndex),
          tenantEmail: optionalAt(emailIndex),
        ),
      );
    }

    return imported;
  }

  static double? _readNumber(String value) {
    final number = double.tryParse(value.replaceAll(',', '.'));
    return number != null && number.isFinite && number >= 0 ? number : null;
  }

  static List<List<String>> _readCsv(Uint8List bytes) {
    final text = utf8.decode(bytes, allowMalformed: true);
    final rows = Csv().decode(text);
    return rows
        .map((row) => row.map((value) => value?.toString() ?? '').toList())
        .toList();
  }

  static List<List<String>> _readXlsx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);

    ArchiveFile? find(String name) {
      for (final file in archive.files) {
        if (file.name == name) return file;
      }
      return null;
    }

    final sheet = find('xl/worksheets/sheet1.xml');
    if (sheet == null) {
      throw const FormatException('The Excel workbook has no readable sheet.');
    }

    final sharedStrings = <String>[];
    final sharedFile = find('xl/sharedStrings.xml');
    if (sharedFile != null) {
      final sharedXml = XmlDocument.parse(
        utf8.decode(sharedFile.content as List<int>),
      );
      for (final item in sharedXml.findAllElements('si')) {
        sharedStrings.add(
          item.findAllElements('t').map((node) => node.innerText).join(),
        );
      }
    }

    final sheetXml = XmlDocument.parse(utf8.decode(sheet.content as List<int>));
    final rows = <List<String>>[];

    for (final rowElement in sheetXml.findAllElements('row')) {
      final cells = <String, String>{};
      for (final cell in rowElement.findAllElements('c')) {
        final reference = cell.getAttribute('r') ?? '';
        var column = '';
        for (var i = 0; i < reference.length; i++) {
          final code = reference.codeUnitAt(i);
          if (code >= 65 && code <= 90) column += reference[i];
        }

        if (column.isEmpty) {
          continue;
        }
        final type = cell.getAttribute('t');
        String value = '';

        if (type == 's') {
          final indexNode = cell.findElements('v').firstOrNull;
          final index = int.tryParse(indexNode?.innerText ?? '') ?? -1;
          if (index >= 0 && index < sharedStrings.length) {
            value = sharedStrings[index];
          }
        } else if (type == 'inlineStr') {
          value = cell
              .findAllElements('t')
              .map((node) => node.innerText)
              .join();
        } else {
          value = cell.findElements('v').firstOrNull?.innerText ?? '';
        }
        cells[column] = value;
      }

      if (cells.isEmpty) {
        rows.add([]);
        continue;
      }

      final highest = cells.keys
          .map(_columnIndex)
          .fold<int>(-1, (highest, index) => index > highest ? index : highest);
      final row = List<String>.filled(highest + 1, '');
      for (final entry in cells.entries) {
        row[_columnIndex(entry.key)] = entry.value;
      }
      rows.add(row);
    }

    return rows;
  }

  static int _columnIndex(String column) {
    var index = 0;
    for (var i = 0; i < column.length; i++) {
      index = index * 26 + (column.codeUnitAt(i) - 64);
    }
    return index - 1;
  }

  static List<List<Object>> _officeRows(List<Room> rooms) => [
    [
      'Name',
      'Block',
      'Floor',
      'Area',
      'Monthly Rent',
      'Status',
      'Room Notes',
      'Tenant Name',
      'Tenant Phone',
      'Alternate Phone',
      'Tenant Email',
      'Lease Start',
      'Lease End',
      'Next Payment Due',
    ],
    for (final room in rooms)
      [
        room.code,
        room.block,
        room.floor,
        room.areaValue ?? '',
        room.rentValue ?? '',
        room.isOccupied ? 'Occupied' : 'Vacant',
        room.roomNotes ?? '',
        room.tenantName ?? '',
        room.tenantPhone ?? '',
        room.tenantAlternatePhone ?? '',
        room.tenantEmail ?? '',
        room.tenantStartDate ?? '',
        room.tenantEndDate ?? '',
        room.nextPaymentDate ?? '',
      ],
  ];

  static Uint8List exportCsv(List<Room> rooms) {
    return Uint8List.fromList(utf8.encode(Csv().encode(_officeRows(rooms))));
  }

  static Uint8List exportXlsx(List<Room> rooms) {
    final rows = _officeRows(rooms);

    final sheetRows = StringBuffer();
    for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) {
      final cells = StringBuffer();
      for (
        var columnIndex = 0;
        columnIndex < rows[rowIndex].length;
        columnIndex++
      ) {
        final reference = '${_columnName(columnIndex)}${rowIndex + 1}';
        final value = rows[rowIndex][columnIndex];
        if (value is num) {
          cells.write('<c r="$reference"><v>$value</v></c>');
        } else {
          cells.write(
            '<c r="$reference" t="inlineStr"><is><t xml:space="preserve">${_escapeXml(value.toString())}</t></is></c>',
          );
        }
      }
      sheetRows.write('<row r="${rowIndex + 1}">$cells</row>');
    }

    final sheetXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData>$sheetRows</sheetData></worksheet>';

    final archive = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', _contentTypesXml()))
      ..addFile(ArchiveFile.string('_rels/.rels', _rootRelsXml()))
      ..addFile(ArchiveFile.string('xl/workbook.xml', _workbookXml()))
      ..addFile(
        ArchiveFile.string('xl/_rels/workbook.xml.rels', _workbookRelsXml()),
      )
      ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', sheetXml));

    return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
  }

  static String _columnName(int index) {
    var result = '';
    var value = index + 1;
    while (value > 0) {
      value--;
      result = String.fromCharCode(65 + (value % 26)) + result;
      value ~/= 26;
    }
    return result;
  }

  static String _escapeXml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _contentTypesXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
      '</Types>';

  static String _rootRelsXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
      '</Relationships>';

  static String _workbookXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
      '<sheets><sheet name="Rooms" sheetId="1" r:id="rId1"/></sheets></workbook>';

  static String _workbookRelsXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
      '</Relationships>';
}
