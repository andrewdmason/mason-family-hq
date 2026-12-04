-- Words: a third level, 'adult', the parents' own bank in the Tuttles app
-- (src/lib/words/content/adult.json). Each of the four tables that name a
-- level lets it in. The checks were written inline (00222_words.sql), so they
-- carry whatever name Postgres gave them: they're found by what they check.

DO $$
DECLARE
  t text;
  c record;
BEGIN
  FOREACH t IN ARRAY ARRAY['words_profiles', 'words_progress', 'words_sessions', 'words_answers'] LOOP
    FOR c IN
      SELECT conname FROM pg_constraint
      WHERE conrelid = ('public.' || t)::regclass AND contype = 'c' AND pg_get_constraintdef(oid) LIKE '%level%'
    LOOP
      EXECUTE format('ALTER TABLE public.%I DROP CONSTRAINT %I', t, c.conname);
    END LOOP;
    EXECUTE format('ALTER TABLE public.%I ADD CONSTRAINT %I CHECK (level IN (''lower'', ''middle'', ''adult''))', t, t || '_level_check');
  END LOOP;
END $$;
