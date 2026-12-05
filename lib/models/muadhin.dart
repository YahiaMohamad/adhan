/// A muadhin voice. Every voice has two recordings: the normal adhan and a
/// separate Fajr adhan (with "الصلاة خير من النوم").
class Muadhin {
  final String id;
  final String nameArabic;
  final String description;
  final String downloadUrl;
  final String fajrDownloadUrl;

  const Muadhin({
    required this.id,
    required this.nameArabic,
    required this.description,
    required this.downloadUrl,
    required this.fajrDownloadUrl,
  });

  String get fileName => 'adhan_$id.mp3';
  String get fajrFileName => 'adhan_${id}_fajr.mp3';

  static const List<Muadhin> defaultList = [
    Muadhin(
      id: 'maquah',
      nameArabic: 'أذان الحرم المكي',
      description: 'الأذان المكي من المسجد الحرام',
      downloadUrl: 'https://cdn.mawaqit.net/audio/adhan-maquah.mp3',
      fajrDownloadUrl: 'https://cdn.mawaqit.net/audio/adhan-maquah-fajr.mp3',
    ),
    Muadhin(
      id: 'madina',
      nameArabic: 'أذان الحرم النبوي',
      description: 'الأذان المدني من المسجد النبوي',
      downloadUrl: 'https://cdn.mawaqit.net/audio/adhan-madina.mp3',
      fajrDownloadUrl: 'https://cdn.mawaqit.net/audio/adhan-madina-fajr.mp3',
    ),
    Muadhin(
      id: 'egypt',
      nameArabic: 'الأذان المصري',
      description: 'الأداء المصري الأصيل',
      downloadUrl: 'https://cdn.mawaqit.net/audio/adhan-egypt.mp3',
      fajrDownloadUrl: 'https://cdn.mawaqit.net/audio/adhan-egypt-fajr.mp3',
    ),
    Muadhin(
      id: 'quds',
      nameArabic: 'أذان القدس',
      description: 'أذان المسجد الأقصى',
      downloadUrl: 'https://cdn.mawaqit.net/audio/adhan-quds.mp3',
      fajrDownloadUrl: 'https://cdn.mawaqit.net/audio/adhan-quds-fajr.mp3',
    ),
    Muadhin(
      id: 'algeria',
      nameArabic: 'الأذان الجزائري',
      description: 'الأداء الجزائري',
      downloadUrl: 'https://cdn.mawaqit.net/audio/adhan-algeria.mp3',
      fajrDownloadUrl: 'https://cdn.mawaqit.net/audio/adhan-algeria-fajr.mp3',
    ),
  ];

  static Muadhin byId(String? id) =>
      defaultList.firstWhere((m) => m.id == id, orElse: () => defaultList.first);
}
