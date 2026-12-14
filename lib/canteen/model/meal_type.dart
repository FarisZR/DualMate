enum MealType {
  vegan("🌱"),
  vegetarian("🥗"),
  pork("🐷"),
  beef("🐄"),
  poultry("🍗"),
  fish("🐟"),
  healthy("💪");

  const MealType(this.emoji);

  final String emoji;
}

List<MealType> mealTypesFromStorage(String? value) {
  if (value == null || value.trim().isEmpty) return [];
  final byName = MealType.values.asNameMap();
  return value
      .split(',')
      .map((entry) => byName[entry.trim()])
      .whereType<MealType>()
      .toList();
}

String mealTypesToStorage(List<MealType> mealTypes) {
  return mealTypes.map((type) => type.name).join(',');
}
