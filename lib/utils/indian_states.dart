/// Canonical list of all Indian States and Union Territories for Geo-State Filtering.
class IndianStates {
  IndianStates._();

  static const List<String> all = [
    'Andaman and Nicobar Islands',
    'Andhra Pradesh',
    'Arunachal Pradesh',
    'Assam',
    'Bihar',
    'Chandigarh',
    'Chhattisgarh',
    'Dadra and Nagar Haveli and Daman and Diu',
    'Delhi',
    'Goa',
    'Gujarat',
    'Haryana',
    'Himachal Pradesh',
    'Jammu and Kashmir',
    'Jharkhand',
    'Karnataka',
    'Kerala',
    'Ladakh',
    'Lakshadweep',
    'Madhya Pradesh',
    'Maharashtra',
    'Manipur',
    'Meghalaya',
    'Mizoram',
    'Nagaland',
    'Odisha',
    'Puducherry',
    'Punjab',
    'Rajasthan',
    'Sikkim',
    'Tamil Nadu',
    'Telangana',
    'Tripura',
    'Uttar Pradesh',
    'Uttarakhand',
    'West Bengal',
  ];

  /// Normalizes Android/OS geocoder state aliases into canonical Indian state names.
  static String? normalize(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim();
    final lower = clean.toLowerCase();

    if (lower == 'nct of delhi' || lower == 'national capital territory of delhi' || lower == 'new delhi') {
      return 'Delhi';
    }
    if (lower == 'orissa') return 'Odisha';
    if (lower == 'uttaranchal') return 'Uttarakhand';
    if (lower == 'pondicherry') return 'Puducherry';
    if (lower.contains('jammu') && lower.contains('kashmir')) return 'Jammu and Kashmir';
    if (lower.contains('andaman')) return 'Andaman and Nicobar Islands';
    if (lower.contains('dadra') || lower.contains('daman')) {
      return 'Dadra and Nagar Haveli and Daman and Diu';
    }

    for (final st in all) {
      if (st.toLowerCase() == lower) return st;
    }
    return clean;
  }
}
