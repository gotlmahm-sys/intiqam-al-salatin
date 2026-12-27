const fs=require('fs');
const {PGlite}=require('@electric-sql/pglite');
(async()=>{
const db=new PGlite();
await db.exec(`create role authenticated; create role anon; create role service_role bypassrls;
create schema auth;create schema storage;create schema extensions;
create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb,created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create table storage.objects(id uuid primary key,bucket_id text,name text,owner uuid);
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create function storage.foldername(text) returns text[] language sql as $$select string_to_array($1,'/')$$;
create publication supabase_realtime;`);
for(const f of [...fs.readdirSync('supabase/migrations').filter(x=>x.endsWith('.sql')).sort().map(x=>'supabase/migrations/'+x),'supabase/tests/confirmed_operations.sql']){
let s=fs.readFileSync(f,'utf8').replace(/create extension if not exists "(pgcrypto|uuid-ossp)"[^;]*;/ig,'');
try{await db.exec(s)}catch(e){console.error(f,e.message,e.detail,e.where,s.slice(Math.max(0,e.position-50),Number(e.position)+80));process.exit(1)}
}
console.log('SQL OK');await db.close();
})().catch(e=>{console.error(e.message);process.exit(1)});

