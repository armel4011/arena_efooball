import 'package:arena/data/repositories/competition_media_repository.dart';
import 'package:file_picker/file_picker.dart';

/// Ouvre le sélecteur d'images (mobile et Windows), envoie l'image choisie
/// dans `competition-media` et renvoie son URL publique. Null = annulé.
///
/// Lève une [FormatException] lisible si le fichier est refusé (format,
/// taille) ; les erreurs réseau remontent telles quelles.
Future<String?> pickAndUploadCompetitionImage(
  CompetitionMediaRepository repo, {
  required String kind,
}) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    withData: true,
  );
  if (result == null || result.files.isEmpty) return null;
  final file = result.files.first;
  final bytes = file.bytes;
  if (bytes == null) {
    throw const FormatException('Impossible de lire cette image.');
  }
  return repo.uploadImage(bytes: bytes, fileName: file.name, kind: kind);
}
