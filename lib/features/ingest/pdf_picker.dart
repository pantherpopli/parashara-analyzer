import 'package:file_selector/file_selector.dart';

typedef PdfPicker = Future<SelectedPdf?> Function();

final class SelectedPdf {
  const SelectedPdf({
    required this.name,
    required this.size,
    required this.openRead,
  });

  final String name;
  final int size;
  final Stream<List<int>> Function() openRead;
}

Future<SelectedPdf?> choosePdf() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PDF documents',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
      ),
    ],
  );
  if (file == null) return null;
  return SelectedPdf(
    name: file.name,
    size: await file.length(),
    openRead: file.openRead,
  );
}
