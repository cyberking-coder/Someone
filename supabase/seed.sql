-- Local development seed. Runs on `supabase db reset` only; never applied to hosted projects.
-- Policy versions point at DRAFT placeholders (docs/legal/*_DRAFT.md). content_hash is the SHA-256
-- of the file; scripts/check-policy-hashes.sh verifies they match. Drafts are not legal text.
insert into public.policy_versions (policy_type, version, content_hash, is_draft, effective_at) values
  ('TERMS',   'draft-0.1', '1fc02c54ff6eae52615eb55ceee82864bea43656c7bf1a14c79f0ca0c6a29781', true, '2026-12-01T00:00:00Z'),
  ('PRIVACY', 'draft-0.1', '4d03d2f95d551181070d91b04f79ce0a1291f92ee1794fe7e35cae266b3bcd1e', true, '2026-12-01T00:00:00Z')
on conflict (policy_type, version) do nothing;
