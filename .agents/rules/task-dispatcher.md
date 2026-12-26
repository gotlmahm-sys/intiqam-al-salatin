# Task Dispatcher & On-Demand Skill Orchestrator (انتقام السلاطين)

At the start of every task in this workspace, follow **On-Demand Skill Loading + Progressive Disclosure** to minimize context/credit usage without sacrificing engineering rigor:

1. **Classify & Scope:** Identify the task type, target roles, and whether it touches UI, Data Tables/Templates, War/Coordinator UX, Calculators, Auth/RBAC/RLS, Database, or Performance.
2. **Consult Index First:** Read `.project/SPEC_INDEX.md` (lightweight index only) to locate the exact spec sections needed. **NEVER** load all docs (`PROJECT_SPEC.md`, `ARCHITECTURE.md`, `DECISIONS_LOG.md`, `FEATURES_MAP.md`) upfront.
3. **Select Only Required Skills (2–5 typically):** Based on the Antigravity skill descriptions in `.agents/skills/*/SKILL.md`, activate **ONLY** the skills required (including implicit ones like `auth-rbac-and-rls-security` for permission changes, `arabic-rtl-and-responsive` for UI, or `testing-and-quality-gates` for code changes). Never load all 10 skills at once; for full-project audits, partition by domain sequentially.
4. **Progressive Disclosure:** Read only the selected `SKILL.md` files, and read their `references/` files ONLY if the task requires that deep detail. Never re-read skills/docs already in context.
5. **Engineering Sequence & Conflict Check:** Execute in dependency order (`Requirements -> DB/Security -> Architecture/State -> UX/RTL/Tables -> Flutter -> Testing -> Doc-as-Code`). If two skills or code vs spec conflict, check `.project/SPEC_INDEX.md` Priority Hierarchy; if unresolved, log in `.project/OPEN_DECISIONS.md` and ask the user.
6. **Mandatory Visual Identity (for any UI):** `#1746A2` Royal Blue, `#145DE0` Active Blue, `#F5F6F9` BG, `#FFFFFF` Cards, `#F1F3F7` Inputs, `#172033` Text/Numbers, `#52607A` Labels, `IBM Plex Sans Arabic` + `FontFeature.tabularFigures()`, Compact UI, NO gold/yellow/green as primary or for numbers.
7. **Quality Gates & Protection:** Before reporting completion, verify `.project/QUALITY_GATES.md` (`dart analyze` = 0 issues, `flutter test` evidence, Doc-as-Code). Never mutate live Supabase, Firebase Hosting Production, or run `git push --force` / rewrite history without explicit owner permission.
8. **Permanent GitHub Synchronization (Approved Owner Rule):** Every approved implementation task in `انتقام جديد` MUST follow `docs/product/GITHUB_WORKFLOW.md` at start and end: run `node scripts/secret_scan.mjs` + `dart analyze` + `flutter test`, review `git diff` and staged files, then `git commit` and `git push origin main` (no separate permission needed for safe commits/pushes; STOP immediately if any secret or test failure is detected).

9. **File-Path Skill Routing Triggers (انتقام جديد):**
   - `lib/profile/**`, `lib/calculators/**` -> `ui-ux-design-system`, `arabic-rtl-and-responsive`, `flutter-architecture-and-state` (الأرقام بالأسود، الوحدات العربية `#476DA8`، `Null != 0`).
   - `lib/war/**`, `lib/coordinator/**`, `lib/features/services/kingdom_statistics_engine.dart` -> `war-operations-and-coordinator-ux`, `data-tables-and-custom-templates`, `auth-rbac-and-rls-security`.
   - `lib/evolution/**`, `lib/owner/**` -> `product-requirements-and-change`, `data-tables-and-custom-templates`, `supabase-postgres-and-data`.
   - `supabase/migrations/**`, `lib/rbac/**`, `lib/auth/**`, `*leaderboard*` -> `auth-rbac-and-rls-security`, `supabase-postgres-and-data`.
   - `firebase.json`, `pubspec.yaml`, الجداول الكثيفة (`100–300` صف) -> `performance-and-operations`, `testing-and-quality-gates`.
