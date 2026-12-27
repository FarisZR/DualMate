import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

Future<String> getDatabasePath(String databaseName) async {
  final directory = await getApplicationDocumentsDirectory();
  return join(directory.path, databaseName);
}
