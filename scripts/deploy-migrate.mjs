#!/usr/bin/env node
/**
 * Apply pending Supabase migrations before a production deploy,
 * so the app can never ship ahead of the schema it needs.
 *
 * Why this lives in the build and not in CI: the migration workflow and Vercel used to
 * run as independent reactions to the same push, with no ordering between them. On
 * 2026-08-07 the migration failed (a bad Supabase CLI release) and the app deployed
 * anyway — the deployed code selected a column that didn't exist, and because a failed
 * PostgREST select reads as "no row", the reader's quiz pages answered "not found"
 * rather than erroring. A red check in one system can't stop a deploy in the other.
 *
 * A failing build is the one lever that does stop it. So: migrate, then build. If the
 * migration fails the build dies here, nothing new is published, and the previous
 * deployment keeps serving the schema it was written against.
 *
 * Skew is now one-directional. The schema can be ahead of the code (a migration
 * applied, then `next build` failed) — that's the safe direction, since an unused
 * column harms nothing. The code can no longer be ahead of the schema.
 *
 * Two hosts can run it:
 *   - Vercel runs it at the start of `npm run build`, for production builds only.
 *   - Railway runs it as the service's pre-deploy command (`npm run migrate:deploy`),
 *     after the build and before the new version takes traffic. A failure there stops
 *     the deploy just the same. During Railway's build it does nothing.
 * Preview deployments and local `npm run build` skip it entirely, so nothing here can
 * touch production from a branch or a laptop.
 *
 * On Railway, MIGRATE_ON_DEPLOY must say "on" or "off". Only one host may apply
 * migrations: while Vercel still serves the site, Railway's says "off".
 */

import { spawnSync } from "node:child_process";

// Pinned deliberately. An unpinned CLI is what broke migrations on 2026-08-07 with no
// change on our side — see .github/workflows/migrate.yml. Bump both together.
const SUPABASE_CLI = "supabase@2.111.0";

const log = (msg) => console.log(`[deploy-migrate] ${msg}`);

if (process.argv.includes("--railway-pre-deploy")) {
  // A pull request's environment copies production's variables, so the environment's
  // name decides first, and the switch only counts in production.
  const environment = process.env.RAILWAY_ENVIRONMENT_NAME;
  if (environment !== "production") {
    log(`Railway environment ${environment ?? "(unset)"} is not production, skipping migrations.`);
    process.exit(0);
  }
  const migrate = process.env.MIGRATE_ON_DEPLOY;
  if (migrate === "off") {
    log("MIGRATE_ON_DEPLOY=off, skipping migrations.");
    process.exit(0);
  }
  if (migrate !== "on") {
    console.error(
      `[deploy-migrate] MIGRATE_ON_DEPLOY must be "on" or "off" in production, got ${migrate ?? "(unset)"}. ` +
        `Refusing to deploy without knowing whether the schema is someone else's job.`
    );
    process.exit(1);
  }
} else if (process.env.VERCEL_ENV !== "production") {
  // Vercel sets VERCEL_ENV to production | preview | development.
  log(`VERCEL_ENV=${process.env.VERCEL_ENV ?? "(unset)"} — not a Vercel production build, skipping migrations.`);
  process.exit(0);
}

const token = process.env.SUPABASE_ACCESS_TOKEN;
const projectRef = process.env.SUPABASE_PROJECT_REF;

// Fail loudly rather than skipping. A silent skip on missing credentials would
// reintroduce the exact failure this script exists to prevent: a production deploy
// that never checked whether its schema was applied.
if (!token || !projectRef) {
  const missing = [
    !token && "SUPABASE_ACCESS_TOKEN",
    !projectRef && "SUPABASE_PROJECT_REF",
  ].filter(Boolean);
  console.error(
    `[deploy-migrate] Missing required production env: ${missing.join(", ")}.\n` +
      `[deploy-migrate] Add them to the host's production environment. ` +
      `Refusing to deploy: an unmigrated deploy is how the app ends up serving a schema that isn't there.`
  );
  process.exit(1);
}

/** Run a CLI step, streaming output into the build log; return false on any failure. */
function run(label, args) {
  log(`${label}…`);
  const result = spawnSync("npx", ["--yes", SUPABASE_CLI, ...args], {
    stdio: "inherit",
    env: { ...process.env, SUPABASE_ACCESS_TOKEN: token },
  });
  if (result.error) {
    console.error(`[deploy-migrate] ${label} could not start: ${result.error.message}`);
    return false;
  }
  if (result.status !== 0) {
    console.error(`[deploy-migrate] ${label} failed (exit ${result.status}).`);
    return false;
  }
  return true;
}

// `link` writes the target project ref locally; `db push` applies everything pending.
// --include-all so a migration numbered below an already-applied one still goes out
// (branches merge out of order here).
const ok =
  run("Linking Supabase project", ["link", "--project-ref", projectRef]) &&
  run("Pushing pending migrations", ["db", "push", "--include-all"]);

if (!ok) {
  console.error(
    `[deploy-migrate] Migrations did not apply — failing the deploy on purpose so this ` +
      `commit is not published. The previous deployment keeps serving; fix the migration ` +
      `(or the CLI pin) and redeploy.`
  );
  process.exit(1);
}

log("Schema is current — continuing the deploy.");
