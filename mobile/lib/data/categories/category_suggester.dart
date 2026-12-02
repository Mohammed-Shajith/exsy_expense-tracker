import '../local/app_database.dart';

/// Suggests a category by matching keywords against merchant/payee text.
/// Matches by category *name* (not a fixed id) so it keeps working if
/// categories are ever re-seeded with different ids. Always a suggestion,
/// never forced - the UI lets the user override it.
class CategorySuggester {
  CategorySuggester._();

  // Whole words or phrases only: "ola" (the cab app) mustn't match
  // "Chocolate", nor "tea" "Steam". Food is checked first, so "coffee shop"
  // is food, not shopping.
  static const Map<String, List<String>> _keywordsByCategory = {
    'Food & Dining': [
      'swiggy',
      'zomato',
      'restaurant',
      'restaurants',
      'cafe',
      'cafeteria',
      'coffee',
      'pizza',
      'burger',
      'food',
      'foods',
      'dine',
      'dining',
      'eatery',
      'kitchen',
      'starbucks',
      'dominos',
      'kfc',
      'mcdonalds',
      "mcdonald's",
      'subway',
      'shawarma',
      'biryani',
      'bakery',
      'bakers',
      'bake',
      'cakes',
      'cake',
      'hotel',
      'mess',
      'tiffin',
      'tiffins',
      'canteen',
      'dhaba',
      'bhavan',
      'tea',
      'chai',
      'juice',
      'juices',
      'sweets',
      'sweet',
      'snacks',
      'chaat',
      'pani puri',
      'pani poori',
      'panipuri',
      'momos',
      'rolls',
      'ice cream',
      'icecream',
      'dosa',
      'idli',
      'parotta',
      'haldiram',
      'haldirams',
      'saravana',
      'a2b',
    ],
    'Groceries': [
      'zepto',
      'blinkit',
      'bigbasket',
      'grofers',
      'instamart',
      'grocery',
      'groceries',
      'supermarket',
      'super market',
      'dmart',
      'reliance fresh',
      'more retail',
      'provisions',
      'kirana',
      'vegetables',
      'fruits',
    ],
    'Transport': [
      'uber',
      'ola',
      'rapido',
      'metro',
      'irctc',
      'redbus',
      'petrol',
      'fuel',
      'parking',
      'toll',
      'fastag',
      'cab',
      'taxi',
      'auto',
    ],
    'Shopping': [
      'amazon',
      'flipkart',
      'myntra',
      'ajio',
      'meesho',
      'nykaa',
      'shop',
      'shopping',
      'mall',
      'store',
      'stores',
    ],
    'Bills & Utilities': [
      'electricity',
      'water bill',
      'broadband',
      'wifi',
      'internet',
      'recharge',
      'prepaid',
      'postpaid',
      'airtel',
      'jio',
      'myjio',
      'vodafone',
      'gas bill',
      'dth',
      'utility',
    ],
    'Entertainment': [
      'netflix',
      'prime video',
      'hotstar',
      'spotify',
      'bookmyshow',
      'movie',
      'movies',
      'cinema',
      'cinemas',
      'pvr',
      'inox',
    ],
    'Health': [
      'pharmacy',
      'pharma',
      'apollo',
      'medplus',
      'hospital',
      'clinic',
      'doctor',
      'medical',
      'medicals',
      'diagnostic',
      'diagnostics',
      '1mg',
      'practo',
    ],
  };

  static final _patterns = {
    for (final entry in _keywordsByCategory.entries)
      entry.key: RegExp(
        '(?<![a-z0-9])(?:${entry.value.map(RegExp.escape).join('|')})(?![a-z0-9])',
        caseSensitive: false,
      ),
  };

  static LocalCategory? suggest(
    String? merchant,
    List<LocalCategory> categories,
  ) {
    if (merchant == null || merchant.trim().isEmpty) return null;
    for (final entry in _patterns.entries) {
      if (!entry.value.hasMatch(merchant)) continue;
      for (final category in categories) {
        if (category.name == entry.key) return category;
      }
    }
    return null;
  }
}
