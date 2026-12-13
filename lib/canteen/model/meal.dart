import 'package:dualmate/canteen/model/meal_type.dart';

class Meal {
  final DateTime date;
  final String name;
  final String category;
  final double price;
  final List<String> notes;
  final List<MealType> mealTypes;

  Meal({
    required this.date,
    required this.name,
    required this.category,
    required this.price,
    required this.notes,
    required this.mealTypes,
  });
}
