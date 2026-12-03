class Credentials {
  final String password;
  final String username;

  Credentials(this.username, this.password);

  static bool isUsernameMissing(String? value) => value?.trim().isEmpty ?? true;
  static bool isPasswordMissing(String? value) => value?.isEmpty ?? true;

  bool allFieldsFilled() =>
      !isUsernameMissing(username) && !isPasswordMissing(password);
}
