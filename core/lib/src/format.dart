/// Indian digit grouping for rupee amounts, e.g. 1234567 -> 12,34,567.
String formatInr(int value) {
  final s = value.abs().toString();
  final negative = value < 0;
  String out;
  if (s.length <= 3) {
    out = s;
  } else {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    out = '${groups.join(',')},$last3';
  }
  return negative ? '-₹$out' : '₹$out';
}

/// Plain grouping without the rupee sign.
String formatInrPlain(int value) => formatInr(value).replaceAll('₹', '').replaceAll('-', '');
