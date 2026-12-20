import 'package:hymn_app/data/token_storage.dart';

class FakeTokenStorage implements TokenStorage {
  FakeTokenStorage({
    AuthTokens? initial,
    this.failRead = false,
    this.failWrite = false,
    this.failClear = false,
  }) : _tokens = initial;

  AuthTokens? _tokens;

  /// When true the matching call throws instead of touching the tokens.
  bool failRead;
  bool failWrite;
  bool failClear;

  int readCount = 0;
  int writeCount = 0;
  int clearCount = 0;

  /// What is stored right now, without counting as a read.
  AuthTokens? get current => _tokens;

  @override
  Future<AuthTokens?> read() async {
    readCount++;
    if (failRead) throw StateError('fake read failure');
    return _tokens;
  }

  @override
  Future<void> write(AuthTokens tokens) async {
    writeCount++;
    if (failWrite) throw StateError('fake write failure');
    _tokens = tokens;
  }

  @override
  Future<void> clear() async {
    clearCount++;
    if (failClear) throw StateError('fake clear failure');
    _tokens = null;
  }
}
