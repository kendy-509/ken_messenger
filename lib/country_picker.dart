import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'nav.dart';

/// Yon peyi ak kòd telefòn li. Moun lan chwazi peyi l,
/// kòd la chanje otomatikman (pa +509 sèlman ankò).
class Country {
  const Country(this.name, this.code, this.iso);

  final String name;
  final String code;
  final String iso;

  /// Vrè imaj drapo a (emoji drapo pa rann sou tout telefòn).
  String get flagAsset => 'assets/flags/${iso.toLowerCase()}.png';

  /// Non peyi a nan lang app la (fransè = defò).
  String get localizedName =>
      _countryNames[AppSettings.instance.language.value]?[iso] ?? name;
}

const Map<String, Map<String, String>> _countryNames = {
  'ht': {
    'HT': 'Ayiti',
    'ZA': 'Afrik di Sid',
    'DZ': 'Aljeri',
    'DE': 'Almay',
    'AO': 'Angola',
    'SA': 'Arabi Sawoudit',
    'AR': 'Ajantin',
    'AU': 'Ostrali',
    'BS': 'Bahamas',
    'BE': 'Bèljik',
    'BJ': 'Benin',
    'BR': 'Brezil',
    'BF': 'Boukina Faso',
    'CM': 'Kameroun',
    'CA': 'Kanada',
    'CL': 'Chili',
    'CN': 'Lachin',
    'CO': 'Kolonbi',
    'CG': 'Kongo',
    'CI': 'Kòt divwa',
    'CU': 'Kiba',
    'EG': 'Ejip',
    'AE': 'Emira Arab Ini',
    'ES': 'Espay',
    'US': 'Etazini',
    'FR': 'Frans',
    'GA': 'Gabon',
    'GP': 'Gwadloup',
    'GN': 'Gine',
    'GF': 'Giyàn',
    'IN': 'End',
    'IT': 'Itali',
    'JM': 'Jamayik',
    'JP': 'Japon',
    'KE': 'Kenya',
    'MG': 'Madagaskar',
    'ML': 'Mali',
    'MA': 'Mawòk',
    'MQ': 'Matinik',
    'MX': 'Meksik',
    'NE': 'Nijè',
    'NG': 'Nijerya',
    'NL': 'Peyiba',
    'PE': 'Perou',
    'PT': 'Pòtigal',
    'DO': 'Repiblik Dominikèn',
    'GB': 'Wayòm Ini',
    'SN': 'Senegal',
    'CH': 'Lasuis',
    'TD': 'Tchad',
    'TG': 'Togo',
    'TN': 'Tinizi',
    'TR': 'Tiki',
    'VE': 'Venezyela',
  },
  'en': {
    'HT': 'Haiti',
    'ZA': 'South Africa',
    'DZ': 'Algeria',
    'DE': 'Germany',
    'AO': 'Angola',
    'SA': 'Saudi Arabia',
    'AR': 'Argentina',
    'AU': 'Australia',
    'BS': 'Bahamas',
    'BE': 'Belgium',
    'BJ': 'Benin',
    'BR': 'Brazil',
    'BF': 'Burkina Faso',
    'CM': 'Cameroon',
    'CA': 'Canada',
    'CL': 'Chile',
    'CN': 'China',
    'CO': 'Colombia',
    'CG': 'Congo',
    'CI': 'Ivory Coast',
    'CU': 'Cuba',
    'EG': 'Egypt',
    'AE': 'United Arab Emirates',
    'ES': 'Spain',
    'US': 'United States',
    'FR': 'France',
    'GA': 'Gabon',
    'GP': 'Guadeloupe',
    'GN': 'Guinea',
    'GF': 'French Guiana',
    'IN': 'India',
    'IT': 'Italy',
    'JM': 'Jamaica',
    'JP': 'Japan',
    'KE': 'Kenya',
    'MG': 'Madagascar',
    'ML': 'Mali',
    'MA': 'Morocco',
    'MQ': 'Martinique',
    'MX': 'Mexico',
    'NE': 'Niger',
    'NG': 'Nigeria',
    'NL': 'Netherlands',
    'PE': 'Peru',
    'PT': 'Portugal',
    'DO': 'Dominican Republic',
    'GB': 'United Kingdom',
    'SN': 'Senegal',
    'CH': 'Switzerland',
    'TD': 'Chad',
    'TG': 'Togo',
    'TN': 'Tunisia',
    'TR': 'Turkey',
    'VE': 'Venezuela',
  },
  'es': {
    'HT': 'Haití',
    'ZA': 'Sudáfrica',
    'DZ': 'Argelia',
    'DE': 'Alemania',
    'AO': 'Angola',
    'SA': 'Arabia Saudita',
    'AR': 'Argentina',
    'AU': 'Australia',
    'BS': 'Bahamas',
    'BE': 'Bélgica',
    'BJ': 'Benín',
    'BR': 'Brasil',
    'BF': 'Burkina Faso',
    'CM': 'Camerún',
    'CA': 'Canadá',
    'CL': 'Chile',
    'CN': 'China',
    'CO': 'Colombia',
    'CG': 'Congo',
    'CI': 'Costa de Marfil',
    'CU': 'Cuba',
    'EG': 'Egipto',
    'AE': 'Emiratos Árabes Unidos',
    'ES': 'España',
    'US': 'Estados Unidos',
    'FR': 'Francia',
    'GA': 'Gabón',
    'GP': 'Guadalupe',
    'GN': 'Guinea',
    'GF': 'Guayana Francesa',
    'IN': 'India',
    'IT': 'Italia',
    'JM': 'Jamaica',
    'JP': 'Japón',
    'KE': 'Kenia',
    'MG': 'Madagascar',
    'ML': 'Malí',
    'MA': 'Marruecos',
    'MQ': 'Martinica',
    'MX': 'México',
    'NE': 'Níger',
    'NG': 'Nigeria',
    'NL': 'Países Bajos',
    'PE': 'Perú',
    'PT': 'Portugal',
    'DO': 'República Dominicana',
    'GB': 'Reino Unido',
    'SN': 'Senegal',
    'CH': 'Suiza',
    'TD': 'Chad',
    'TG': 'Togo',
    'TN': 'Túnez',
    'TR': 'Turquía',
    'VE': 'Venezuela',
  },
};

/// Ayiti an premye (defò), apre lòt peyi yo nan lòd alfabetik.
const List<Country> kCountries = [
  Country('Haïti', '+509', 'HT'),
  Country('Afrique du Sud', '+27', 'ZA'),
  Country('Algérie', '+213', 'DZ'),
  Country('Allemagne', '+49', 'DE'),
  Country('Angola', '+244', 'AO'),
  Country('Arabie saoudite', '+966', 'SA'),
  Country('Argentine', '+54', 'AR'),
  Country('Australie', '+61', 'AU'),
  Country('Bahamas', '+1242', 'BS'),
  Country('Belgique', '+32', 'BE'),
  Country('Bénin', '+229', 'BJ'),
  Country('Brésil', '+55', 'BR'),
  Country('Burkina Faso', '+226', 'BF'),
  Country('Cameroun', '+237', 'CM'),
  Country('Canada', '+1', 'CA'),
  Country('Chili', '+56', 'CL'),
  Country('Chine', '+86', 'CN'),
  Country('Colombie', '+57', 'CO'),
  Country('Congo', '+242', 'CG'),
  Country("Côte d'Ivoire", '+225', 'CI'),
  Country('Cuba', '+53', 'CU'),
  Country('Égypte', '+20', 'EG'),
  Country('Émirats arabes unis', '+971', 'AE'),
  Country('Espagne', '+34', 'ES'),
  Country('États-Unis', '+1', 'US'),
  Country('France', '+33', 'FR'),
  Country('Gabon', '+241', 'GA'),
  Country('Guadeloupe', '+590', 'GP'),
  Country('Guinée', '+224', 'GN'),
  Country('Guyane', '+594', 'GF'),
  Country('Inde', '+91', 'IN'),
  Country('Italie', '+39', 'IT'),
  Country('Jamaïque', '+1876', 'JM'),
  Country('Japon', '+81', 'JP'),
  Country('Kenya', '+254', 'KE'),
  Country('Madagascar', '+261', 'MG'),
  Country('Mali', '+223', 'ML'),
  Country('Maroc', '+212', 'MA'),
  Country('Martinique', '+596', 'MQ'),
  Country('Mexique', '+52', 'MX'),
  Country('Niger', '+227', 'NE'),
  Country('Nigeria', '+234', 'NG'),
  Country('Pays-Bas', '+31', 'NL'),
  Country('Pérou', '+51', 'PE'),
  Country('Portugal', '+351', 'PT'),
  Country('République dominicaine', '+1809', 'DO'),
  Country('Royaume-Uni', '+44', 'GB'),
  Country('Sénégal', '+221', 'SN'),
  Country('Suisse', '+41', 'CH'),
  Country('Tchad', '+235', 'TD'),
  Country('Togo', '+228', 'TG'),
  Country('Tunisie', '+216', 'TN'),
  Country('Turquie', '+90', 'TR'),
  Country('Venezuela', '+58', 'VE'),
];

/// Nimewo konplè a: kòd peyi a + nimewo lokal la.
/// Si nimewo lokal la kòmanse ak 0 (egzanp 06... an Frans),
/// nou retire 0 a, jan yo ekri l an entènasyonal.
String fullPhoneNumber(Country country, String localNumber) {
  var digits = localNumber.replaceAll(RegExp(r'[^0-9]'), '');
  // Itali: 0 devan an fè pati nimewo entènasyonal la, nou kenbe l.
  if (digits.startsWith('0') && country.iso != 'IT') {
    digits = digits.substring(1);
  }
  return '${country.code}$digits';
}

/// Longè nimewo lokal la (san kòd peyi a, san 0 devan an) pou
/// peyi nou konnen yo. Ayiti = 8 chif egzakteman.
const Map<String, int> _localNumberLengths = {
  'HT': 8,
  'FR': 9,
  'BE': 9,
  'CH': 9,
  'US': 10,
  'CA': 10,
  'DO': 10,
  'BS': 7,
  'JM': 7,
  'CU': 8,
  'GP': 9,
  'GF': 9,
  'MQ': 9,
  'SN': 9,
  'CI': 10,
  'CM': 9,
  'ML': 8,
  'BF': 8,
  'NE': 8,
  'TD': 8,
  'TG': 8,
  'BJ': 8,
  'GN': 9,
  'MG': 9,
  'MA': 9,
  'DZ': 9,
  'TN': 8,
  'EG': 10,
  'NG': 10,
  'KE': 9,
  'ZA': 9,
  'AO': 9,
  'CD': 9,
  'CG': 9,
  'GA': 8,
  'GB': 10,
  'DE': 10,
  'IT': 10,
  'ES': 9,
  'PT': 9,
  'NL': 9,
  'TR': 10,
  'IN': 10,
  'CN': 11,
  'BR': 11,
  'AR': 10,
  'MX': 10,
  'SA': 9,
  'AE': 9,
};

/// Mesaj erè si nimewo lokal la pa bon longè pou peyi a,
/// sinon null. Mesaj la di egzakteman sa ki manke a.
String? phoneValidationError(Country country, String localNumber) {
  var digits = localNumber.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0') && country.iso != 'IT') {
    digits = digits.substring(1);
  }
  if (digits.isEmpty) return AppSettings.instance.t('enterPhone');
  final expected = _localNumberLengths[country.iso];
  if (expected != null) {
    if (digits.length < expected) {
      return AppSettings.instance.t('phoneIncompleteExpected')
          .replaceAll('{n}', '$expected')
          .replaceAll('{country}', country.localizedName)
          .replaceAll('{have}', '${digits.length}');
    }
    if (digits.length > expected) {
      return AppSettings.instance.t('phoneTooLongExpected')
          .replaceAll('{n}', '$expected')
          .replaceAll('{country}', country.localizedName);
    }
    return null;
  }
  if (digits.length < 6) {
    return AppSettings.instance.t('phoneIncompleteCheck');
  }
  if (digits.length > 12) {
    return AppSettings.instance.t('phoneTooLongCheck');
  }
  return null;
}

/// Bouton kòd peyi a: drapo + kòd + ti flèch. Tape l louvri lis la.
class CountryCodeButton extends StatelessWidget {
  const CountryCodeButton({
    super.key,
    required this.country,
    required this.onChanged,
  });

  final Country country;
  final ValueChanged<Country> onChanged;

  Future<void> _pick(BuildContext context) async {
    final chosen = await safeShowModalBottomSheet<Country>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141417),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CountrySheet(selected: country),
    );
    if (chosen != null && context.mounted) onChanged(chosen);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1C1C20),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => _pick(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.asset(
                  country.flagAsset,
                  width: 24,
                  height: 17,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                country.code,
                style: const TextStyle(fontSize: 15, color: Colors.white),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.keyboard_arrow_down,
                size: 18,
                color: Color(0xFF9A9AA2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({required this.selected});

  final Country selected;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final results = q.isEmpty
        ? kCountries
        : kCountries
              .where(
                (c) =>
                    c.name.toLowerCase().contains(q) ||
                    c.localizedName.toLowerCase().contains(q) ||
                    c.code.contains(q),
              )
              .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.78,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 42,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A40),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 14, 10, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppSettings.instance.t('chooseCountry'),
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            AppSettings.instance.t('indicatifAuto'),
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF9A9AA2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => safePop(context),
                      icon: const Icon(
                        Icons.close,
                        size: 22,
                        color: Color(0xFFC9C9D1),
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF1C1C20),
                        shape: const CircleBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(fontSize: 15, color: Colors.white),
                  decoration: InputDecoration(
                    hintText: AppSettings.instance.t('searchCountry'),
                    hintStyle: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFF7C7C84),
                    ),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 20,
                      color: Color(0xFF9A9AA2),
                    ),
                    filled: true,
                    fillColor: const Color(0xFF1C1C20),
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: Color(0xFF8B7CF0),
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(
                          AppSettings.instance.t('noCountryFound'),
                          style: TextStyle(color: Color(0xFF9A9AA2)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                        itemCount: results.length,
                        separatorBuilder: (context, index) => const Divider(
                          height: 1,
                          indent: 74,
                          color: Color(0xFF232328),
                        ),
                        itemBuilder: (context, i) {
                          final country = results[i];
                          final isSelected =
                              country.code == widget.selected.code &&
                              country.name == widget.selected.name;
                          return Material(
                            color: isSelected
                                ? const Color(0xFF8B7CF0)
                                      .withValues(alpha: 0.14)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              onTap: () => safePop(context, country),
                              borderRadius: BorderRadius.circular(14),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1C1C20),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Image.asset(
                                          country.flagAsset,
                                          width: 32,
                                          height: 23,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        country.localizedName,
                                        style: TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      country.code,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF9A9AA2),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 22,
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check_circle,
                                              size: 21,
                                              color: Color(0xFF8B7CF0),
                                            )
                                          : null,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
