import 'package:flutter/material.dart';

/// Yon peyi ak kòd telefòn li. Moun lan chwazi peyi l,
/// kòd la chanje otomatikman (pa +509 sèlman ankò).
class Country {
  const Country(this.name, this.code, this.flag);

  final String name;
  final String code;
  final String flag;
}

/// Ayiti an premye (defò), apre lòt peyi yo nan lòd alfabetik.
const List<Country> kCountries = [
  Country('Haïti', '+509', '🇭🇹'),
  Country('Afrique du Sud', '+27', '🇿🇦'),
  Country('Algérie', '+213', '🇩🇿'),
  Country('Allemagne', '+49', '🇩🇪'),
  Country('Angola', '+244', '🇦🇴'),
  Country('Arabie saoudite', '+966', '🇸🇦'),
  Country('Argentine', '+54', '🇦🇷'),
  Country('Australie', '+61', '🇦🇺'),
  Country('Bahamas', '+1242', '🇧🇸'),
  Country('Belgique', '+32', '🇧🇪'),
  Country('Bénin', '+229', '🇧🇯'),
  Country('Brésil', '+55', '🇧🇷'),
  Country('Burkina Faso', '+226', '🇧🇫'),
  Country('Cameroun', '+237', '🇨🇲'),
  Country('Canada', '+1', '🇨🇦'),
  Country('Chili', '+56', '🇨🇱'),
  Country('Chine', '+86', '🇨🇳'),
  Country('Colombie', '+57', '🇨🇴'),
  Country('Congo', '+242', '🇨🇬'),
  Country("Côte d'Ivoire", '+225', '🇨🇮'),
  Country('Cuba', '+53', '🇨🇺'),
  Country('Égypte', '+20', '🇪🇬'),
  Country('Émirats arabes unis', '+971', '🇦🇪'),
  Country('Espagne', '+34', '🇪🇸'),
  Country('États-Unis', '+1', '🇺🇸'),
  Country('France', '+33', '🇫🇷'),
  Country('Gabon', '+241', '🇬🇦'),
  Country('Guadeloupe', '+590', '🇬🇵'),
  Country('Guinée', '+224', '🇬🇳'),
  Country('Guyane', '+594', '🇬🇫'),
  Country('Inde', '+91', '🇮🇳'),
  Country('Italie', '+39', '🇮🇹'),
  Country('Jamaïque', '+1876', '🇯🇲'),
  Country('Japon', '+81', '🇯🇵'),
  Country('Kenya', '+254', '🇰🇪'),
  Country('Madagascar', '+261', '🇲🇬'),
  Country('Mali', '+223', '🇲🇱'),
  Country('Maroc', '+212', '🇲🇦'),
  Country('Martinique', '+596', '🇲🇶'),
  Country('Mexique', '+52', '🇲🇽'),
  Country('Niger', '+227', '🇳🇪'),
  Country('Nigeria', '+234', '🇳🇬'),
  Country('Pays-Bas', '+31', '🇳🇱'),
  Country('Pérou', '+51', '🇵🇪'),
  Country('Portugal', '+351', '🇵🇹'),
  Country('République dominicaine', '+1809', '🇩🇴'),
  Country('Royaume-Uni', '+44', '🇬🇧'),
  Country('Sénégal', '+221', '🇸🇳'),
  Country('Suisse', '+41', '🇨🇭'),
  Country('Tchad', '+235', '🇹🇩'),
  Country('Togo', '+228', '🇹🇬'),
  Country('Tunisie', '+216', '🇹🇳'),
  Country('Turquie', '+90', '🇹🇷'),
  Country('Venezuela', '+58', '🇻🇪'),
];

/// Nimewo konplè a: kòd peyi a + nimewo lokal la.
/// Si nimewo lokal la kòmanse ak 0 (egzanp 06... an Frans),
/// nou retire 0 a, jan yo ekri l an entènasyonal.
String fullPhoneNumber(Country country, String localNumber) {
  var digits = localNumber.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0')) digits = digits.substring(1);
  return '${country.code}$digits';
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
    final chosen = await showModalBottomSheet<Country>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141417),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CountrySheet(selected: country),
    );
    if (chosen != null) onChanged(chosen);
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
              Text(country.flag, style: const TextStyle(fontSize: 17)),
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
                (c) => c.name.toLowerCase().contains(q) || c.code.contains(q),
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
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Choisissez votre pays',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            "L'indicatif se remplit automatiquement.",
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF9A9AA2),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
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
                    hintText: 'Rechercher un pays ou un indicatif',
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
                    ? const Center(
                        child: Text(
                          'Aucun pays trouvé',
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
                              onTap: () => Navigator.of(context).pop(country),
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
                                      child: Text(
                                        country.flag,
                                        style: const TextStyle(fontSize: 22),
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        country.name,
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
