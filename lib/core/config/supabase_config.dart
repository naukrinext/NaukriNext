/// Central Supabase project configuration for Naukri Next.
/// Never place service_role or secret keys inside client code.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://vcbytyappxbhekqmramg.supabase.co',
  );

  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_CtpBvphsNHLmdDr-UmqwFA_WnloYhcC',
  );
}
