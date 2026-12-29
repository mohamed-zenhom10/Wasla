String? validatePassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) {
    return 'Enter your password';
  }
  if (password.length < 8) {
    return 'Use at least 8 characters';
  }
  return null;
}

String? validatePasswordConfirmation(String password, String? confirmation) {
  final confirm = (confirmation ?? '').trim();
  if (confirm.isEmpty) {
    return 'Confirm your password';
  }
  if (confirm != password.trim()) {
    return 'Passwords do not match';
  }
  return null;
}
