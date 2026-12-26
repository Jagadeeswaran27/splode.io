import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Injectable Supabase client provider so repositories, services, and
/// notifiers can be unit-tested without calling `Supabase.instance` directly.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);
