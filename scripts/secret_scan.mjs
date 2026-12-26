import { execSync } from 'child_process';
import fs from 'fs';
import path from 'path';

const patterns = [
  { name: 'Supabase secret key (sb_secret_)', re: /sb_secret_[A-Za-z0-9_-]{10,}/ },
  { name: 'Private Key Header', re: /-----BEGIN (RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----/ },
  { name: 'Postgres URI with credentials', re: /postgres(ql)?:\/\/[^:\s'"]+?:[^@\s'"]+?@/i },
  { name: 'GitHub Token', re: /\b(ghp|gho|ghu|ghs)_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}/ },
  { name: 'Service Account JSON', re: /"type"\s*:\s*"service_account"/ },
  { name: 'AWS Access Key', re: /\bAKIA[0-9A-Z]{16}\b/ },
  { name: 'Stripe Secret Key', re: /\bsk_(live|test)_[0-9a-zA-Z]{16,}\b/ },
  { name: 'Service Role JWT', re: /"role"\s*:\s*"service_role"/i },
  { name: 'SMTP / DB Password assignment', re: /(DB_PASSWORD|SMTP_PASS|SERVICE_ROLE_KEY|JWT_SECRET)\s*[:=]\s*['"]?[^\s'"]{8,}/i },
];

const binaryExts = new Set(['.png', '.jpg', '.jpeg', '.webp', '.ttf', '.otf', '.woff2', '.wasm', '.ico', '.pdf']);
const skipDirs = new Set(['.git', '.dart_tool', 'build', 'node_modules', '.firebase']);
const stagedOnly = process.argv.includes('--staged');
const findings = [];

function scanContent(filePath, content) {
  const lines = content.split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    for (const p of patterns) {
      if (p.re.test(lines[i])) {
        findings.push({ type: p.name, file: filePath, line: i + 1 });
      }
    }
  }
}

if (stagedOnly) {
  const out = execSync('git diff --cached --name-only --diff-filter=ACMR', { encoding: 'utf8' });
  for (const rel of out.split(/\r?\n/).filter(Boolean)) {
    if (binaryExts.has(path.extname(rel).toLowerCase())) continue;
    if (fs.existsSync(rel) && fs.statSync(rel).isFile()) {
      scanContent(rel, fs.readFileSync(rel, 'utf8'));
    }
  }
} else {
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (skipDirs.has(entry.name)) continue;
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else {
        if (binaryExts.has(path.extname(full).toLowerCase())) continue;
        try {
          execSync(`git check-ignore -q "${full}"`, { stdio: 'ignore' });
          continue; // skip git-ignored local files
        } catch {
          scanContent(full, fs.readFileSync(full, 'utf8'));
        }
      }
    }
  };
  walk('.');
}

if (findings.length > 0) {
  console.error('❌ Secret scan detected potential secrets (values redacted):');
  for (const f of findings) {
    console.error(` - [${f.type}] ${f.file}:${f.line}`);
  }
  process.exit(1);
}
console.log(`✅ Secret scan passed (${stagedOnly ? 'staged files' : 'repository working tree'}).`);
