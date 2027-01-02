/// A muadhin voice. Every voice has two recordings: the normal adhan and a
/// separate Fajr adhan (with "الصلاة خير من النوم").
class Muadhin {
  final String id;

  /// Both recordings together, for showing before a download.
  final int bytes;
  final String nameArabic;
  final String description;
  final String group;
  final String downloadUrl;
  final String fajrDownloadUrl;

  const Muadhin({
    required this.id,
    required this.bytes,
    required this.nameArabic,
    required this.description,
    required this.group,
    required this.downloadUrl,
    required this.fajrDownloadUrl,
  });

  /// False for the voices whose Fajr is borrowed from the Madinah mosque.
  bool get hasOwnFajr => fajrDownloadUrl != _haramFajr || id == 'madina';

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
      bytes: 4320432,
      nameArabic: 'ناصر القطامي',
      description: 'الفجر بصوت الحرم المدني',
      group: modern,
      downloadUrl: '$_own/qatami.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'qatami2',
      bytes: 4880915,
      nameArabic: 'ناصر القطامي (أداء تاني)',
      description: 'الفجر بصوت الحرم المدني',
      group: modern,
      downloadUrl: '$_own/qatami2.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'alafasy',
      bytes: 6622232,
      nameArabic: 'مشاري العفاسي',
      description: 'الفجر بصوته',
      group: modern,
      downloadUrl: '$_own/alafasy.mp3',
      fajrDownloadUrl: '$_own/alafasy_fajr.mp3',
    ),
    Muadhin(
      id: 'dosari',
      bytes: 5762491,
      nameArabic: 'ياسر الدوسري',
      description: 'الفجر بصوته',
      group: modern,
      downloadUrl: '$_own/dosari.mp3',
      fajrDownloadUrl: '$_own/dosari_fajr.mp3',
    ),
    Muadhin(
      id: 'rifaat',
      bytes: 4034966,
      nameArabic: 'محمد رفعت',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/rifaat.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'abdelbasit',
      bytes: 5777668,
      nameArabic: 'عبد الباسط عبد الصمد',
      description: 'الفجر بصوته',
      group: egyptian,
      downloadUrl: '$_own/abdelbasit.mp3',
      fajrDownloadUrl: '$_own/abdelbasit_fajr.mp3',
    ),
    Muadhin(
      id: 'minshawi',
      bytes: 5794992,
      nameArabic: 'محمد صديق المنشاوي',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/minshawi.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'husary',
      bytes: 5703877,
      nameArabic: 'محمود خليل الحصري',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/husary.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'mostafa',
      bytes: 5109539,
      nameArabic: 'مصطفى إسماعيل',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/mostafa.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'banna',
      bytes: 4797741,
      nameArabic: 'محمود علي البنا',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/banna.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'naqshbandi',
      bytes: 3481379,
      nameArabic: 'سيد النقشبندي',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_own/naqshbandi.mp3',
      fajrDownloadUrl: _haramFajr,
    ),
    Muadhin(
      id: 'toubar',
      bytes: 5833961,
      nameArabic: 'نصر الدين طوبار',
      description: 'الفجر بصوته',
      group: egyptian,
      downloadUrl: '$_own/toubar.mp3',
      fajrDownloadUrl: '$_own/toubar_fajr.mp3',
    ),
    Muadhin(
      id: 'egypt',
      bytes: 4150869,
      nameArabic: 'الأذان المصري',
      description: 'الفجر بصوت الحرم المدني',
      group: egyptian,
      downloadUrl: '$_cdn/adhan-egypt.mp3',
      fajrDownloadUrl: '$_cdn/adhan-madina-fajr.mp3',
    ),
    Muadhin(
      id: 'maquah',
      bytes: 3658053,
      nameArabic: 'أذان الحرم المكي',
      description: 'من المسجد الحرام',
      group: mosques,
      downloadUrl: '$_cdn/adhan-maquah.mp3',
      fajrDownloadUrl: '$_cdn/adhan-maquah-fajr.mp3',
    ),
    Muadhin(
      id: 'madina',
      bytes: 4040889,
      nameArabic: 'أذان الحرم النبوي',
      description: 'من المسجد النبوي',
      group: mosques,
      downloadUrl: '$_cdn/adhan-madina.mp3',
      fajrDownloadUrl: '$_cdn/adhan-madina-fajr.mp3',
    ),
    Muadhin(
      id: 'quds',
      bytes: 4887598,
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

/// What rings at Fajr, chosen apart from the other prayers: a voice's Fajr
/// recording, or its normal one (without «الصلاة خير من النوم»).
class FajrSound {
  final Muadhin voice;
  final bool withPhrase;

  const FajrSound(this.voice, {required this.withPhrase});

  String get id => withPhrase ? voice.id : '${voice.id}:normal';
  String get fileName => withPhrase ? voice.fajrFileName : voice.fileName;
  String get url => withPhrase ? voice.fajrDownloadUrl : voice.downloadUrl;

  /// Whose voice is actually heard.
  String get label => withPhrase && !voice.hasOwnFajr
      ? Muadhin.byId('madina').nameArabic
      : voice.nameArabic;

  /// Everything that can be picked: real Fajr recordings first.
  static List<FajrSound> get all => [
        for (final m in Muadhin.defaultList)
          if (m.hasOwnFajr) FajrSound(m, withPhrase: true),
        for (final m in Muadhin.defaultList) FajrSound(m, withPhrase: false),
      ];
}
