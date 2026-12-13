# Excel library decision

- `excel_plus` 2.23.0 is documented as a Dart/Flutter library that creates, reads, edits and writes `.xlsx`, and reads legacy `.xls` BIFF8 files.
- Legacy `.xls` is read-only by design; saving an opened legacy workbook produces `.xlsx`. Therefore full import supports `.xls` and `.xlsx`, while export produces `.xlsx` (and existing CSV export remains available).
- The documented API uses `Excel.decodeBytes(bytes)`, `Excel.createExcel()`, `sheet.appendRow([...CellValue])`, `CellIndex`, and `excel.save()`/`encodeAsync()`.
- The package uses typed `CellValue` subclasses including `TextCellValue`, `IntCellValue`, `DoubleCellValue`, `DateCellValue`, `DateTimeCellValue`, and `BoolCellValue`.
- The package page states MIT licensing and Dart 3.11+ support, compatible with this app's Dart SDK constraint `^3.13.5`.

Sources:

- https://pub.dev/packages/excel_plus
- https://pub.dev/packages/excel_plus/versions/2.23.0/changelog
- https://excel-plus.web.app/read-excel-file
- https://excel-plus.web.app/create-excel-file
