import 'package:supabase_flutter/supabase_flutter.dart' hide Provider;

export 'database/database.dart';
export 'storage/storage.dart';

import 'package:flutter_dotenv/flutter_dotenv.dart';

const String _kDefinedSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String _kDefinedSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

String _safeEnv(String key) {
  try {
    return dotenv.env[key] ?? '';
  } catch (_) {
    return '';
  }
}

String get _kSupabaseUrl =>
    _kDefinedSupabaseUrl.isNotEmpty ? _kDefinedSupabaseUrl : _safeEnv('SUPABASE_URL');
String get _kSupabaseAnonKey => _kDefinedSupabaseAnonKey.isNotEmpty
    ? _kDefinedSupabaseAnonKey
    : _safeEnv('SUPABASE_ANON_KEY');

class SupaFlow {
  SupaFlow._();

  static SupaFlow? _instance;
  static SupaFlow get instance => _instance ??= SupaFlow._();

  final _supabase = Supabase.instance.client;
  static SupabaseClient get client => instance._supabase;

  static Future initialize() => Supabase.initialize(
        url: _kSupabaseUrl,
        anonKey: _kSupabaseAnonKey,
        debug: false,
        authOptions:
            const FlutterAuthClientOptions(authFlowType: AuthFlowType.implicit),
      );
}
