# Hosting on Railway

The website (family.mason.io) moves from Vercel to Railway. The database, sign-in,
file storage and scheduled jobs stay on Supabase.

## The service

| Setting | Value |
| --- | --- |
| Source | `andrewdmason/mason-family-hq`, `main` |
| Region | `us-west2` (California, near the database in `us-west-1`) |
| Build command | `npm run build` |
| Pre-deploy command | `npm run migrate:deploy` |
| Start command | `node_modules/.bin/next start` (not through npm, so a stop signal reaches the server) |
| Health check | `/login` |
| Draining | 300 seconds, so long requests and work left running with `after()` can finish |
| Sleeping | off: scheduled jobs call in every five minutes |

## Variables

Every variable from the Vercel project's Production environment, with the same values, plus:

- `MIGRATE_ON_DEPLOY`: `off` until family.mason.io points at Railway, then `on`. Only one host
  may apply migrations. See `scripts/deploy-migrate.mjs`.
- `NEXT_SERVER_ACTIONS_ENCRYPTION_KEY`: made once with `openssl rand -base64 32` and kept, so
  pages opened before a deploy can still talk to the build after it.

`NEXT_PUBLIC_*` variables are baked in while building: changing one needs a rebuild.

The copy on Railway uses the live database. What you change there is really changed.

## Switching family.mason.io

1. On the Railway address: Google sign-in, Home, Calendar, a Reader book and a Tuttles chat.
   Sign-in there needs `https://<railway address>/auth/callback` in Supabase, Authentication,
   URL Configuration, Redirect URLs.
2. Add family.mason.io to the Railway service and the DNS records it asks for.
3. As it goes live, turn off production deploys on Vercel, then set `MIGRATE_ON_DEPLOY=on`.
4. Check that the scheduled jobs answer: `select status_code, created from net._http_response
   order by created desc limit 10` in Supabase.

The scheduled jobs, the iPhone and Mac apps and the video workers all use family.mason.io, so
they follow it without changes.

To go back: set `MIGRATE_ON_DEPLOY=off`, point DNS back at Vercel and turn its deploys back on.
Keep the Vercel project until Railway has run without trouble for a couple of weeks.
