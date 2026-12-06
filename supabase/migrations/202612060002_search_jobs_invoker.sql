-- Switch public.search_jobs_cursor to SECURITY INVOKER so it respects native RLS
ALTER FUNCTION public.search_jobs_cursor(
  text, text, int, text[], numeric, boolean, int, text[], text[], text[], text[], int, boolean, text, timestamptz, bigint, int
) SECURITY INVOKER;
