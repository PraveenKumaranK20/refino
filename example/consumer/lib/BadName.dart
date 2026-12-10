// Intentional audit fixture: filename, role and error-handling candidates.
class CustomerRepository {
  void refresh() {
    try {
      throw StateError('Synthetic test fixture');
    } catch (_) {}
  }
}
