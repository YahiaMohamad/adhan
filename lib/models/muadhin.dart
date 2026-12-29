/// A muadhin voice. Every voice has two recordings: the normal adhan and a
/// separate Fajr adhan (with "الصلاة خير من النوم").
class Muadhin {
  final String id;
  final String nameArabic;
  final String description;
  final String group;
  final String downloadUrl;
  final String fajrDownloadUrl;

  const Muadhin({
    required this.id,
    required this.nameArabic,
    required this.description,
    required this.group,
    required this.downloadUrl,
    required this.fajrDownloadUrl,
  });

  String get fileName => 'adhan_$id.mp3';
  String get fajrFileName => 'adhan_${id}_fajr.mp3';

  static const modern = 'أصوات معاصرة';
  static const egyptian = 'أصوات مصرية';
  static const mosques = 'الحرمين والأقصى';

  /// Our own recordings, and the ones from Mawaqit.
  static const _own =
      'https://raw.githubusercontent.com/YahiaMohamad/adhan/main/voices';
  static const _cdn = 'https://cdn.mawaqit.net/audio';
  static const _haramFajr = '$_cdn/adhan-madina-fajr.mp3';

  /// In the order shown, one group after the other. The first is the default,
  /// and ships inside the app so it rings without any download.
  static const List<Muadhin> defaultList = [
    Muadhin(
      id: 'qatami',
      nameArabic: 'ناصر القطامي',
      description: 'الفجر بصوت الحرم المدني',
      group: modern,
      downloadUrl: '$_own/qatami.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'qatami2',
      nameArabic: 'ناصر القطامي (أداء تاني)',
      description: 'الفجر بصوت الحرم المدني',
      group: modern,
      downloadUrl: '$_own/qatami2.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'alafasy',
      nameArabic: 'مشاري العفاسي',
      description: 'الفجر بصوته',
      group: modern,
      downloadUrl: '$_own/alafasy.mp3',
      fajrDownloadUrl: '$_own/alafasy_fajr.mp3',
    ),
    Muadhin(
      id: 'dosari',
      nameArabic: 'ياسر الدوسري',
      description: 'الفجر بصوته',
      group: modern,
      downloadUrl: '$_own/dosari.mp3',
      fajrDownloadUrl: '$_own/dosari_fajr.mp3',
    ),
    Muadhin(
      id: 'rifaat',
      nameArabic: 'محمد رفعت',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/rifaat.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'abdelbasit',
      nameArabic: 'عبد الباسط عبد الصمد',
      description: 'الفجر بصوته',
      group: egyptian,
      downloadUrl: '$_own/abdelbasit.mp3',
      fajrDownloadUrl: '$_own/abdelbasit_fajr.mp3',
    ),
    Muadhin(
      id: 'minshawi',
      nameArabic: 'محمد صديق المنشاوي',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/minshawi.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'husary',
      nameArabic: 'محمود خليل الحصري',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/husary.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'mostafa',
      nameArabic: 'مصطفى إسماعيل',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/mostafa.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'banna',
      nameArabic: 'محمود علي البنا',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/banna.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'naqshbandi',
      nameArabic: 'سيد النقشبندي',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/naqshbandi.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'toubar',
      nameArabic: 'نصر الدين طوبار',
      description: 'الفجر بصوته',
      group: egyptian,
      downloadUrl: '$_own/toubar.mp3',
      fajrDownloadUrl: '$_own/toubar_fajr.mp3',
    ),
    Muadhin(
      id: 'egypt',
      nameArabic: 'الأذان المصري',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_cdn/adhan-egypt.mp3',
      fajrDownloadUrl: '$_cdn/adhan-madina-fajr.mp3',
    ),
    Muadhin(
      id: 'maquah',
      nameArabic: 'أذان الحرم المكي',
      description: 'من المسجد الحرام',
      group: mosques,
      downloadUrl: '$_cdn/adhan-maquah.mp3',
      fajrDownloadUrl: '$_cdn/adhan-maquah-fajr.mp3',
    ),
    Muadhin(
      id: 'madina',
      nameArabic: 'أذان الحرم النبوي',
      description: 'من المسجد النبوي',
      group: mosques,
      downloadUrl: '$_cdn/adhan-madina.mp3',
      fajrDownloadUrl: '$_cdn/adhan-madina-fajr.mp3',
    ),
    Muadhin(
      id: 'quds',
      nameArabic: 'أذان القدس',
      description: 'من المسجد الأقصى',
      group: mosques,
      downloadUrl: '$_cdn/adhan-quds.mp3',
      fajrDownloadUrl: '$_cdn/adhan-quds-fajr.mp3',
    ),
  ];

  static Muadhin byId(String? id) =>
      defaultList.firstWhere((m) => m.id == id, orElse: () => defaultList.first);
}
