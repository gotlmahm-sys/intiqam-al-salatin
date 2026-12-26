import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, idempotency-key',
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const idempotencyKey = req.headers.get('idempotency-key')?.trim() ?? '';
    const body = await req.json();
    const rawToken = String(body.rawToken ?? body.rawCode ?? '').trim();
    const cleanEmail = String(body.email ?? '').trim().toLowerCase();
    const cleanPassword = String(body.password ?? '');
    const displayName = String(body.displayName ?? '').trim();
    const inGameUid = String(body.inGameUid ?? '').trim();

    if (!rawToken || !cleanEmail || cleanPassword.length < 6) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'البيانات غير مكتملة: يلزم رمز الدعوة، البريد الإلكتروني، وكلمة مرور من 6 أحرف على الأقل.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(
        JSON.stringify({ success: false, error: 'إعدادات الخادم السحابية غير مكتملة.' }),
        { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    // 1. فحص Idempotency-Key لمنع التنفيذ المزدوج
    if (idempotencyKey) {
      const { data: existingIdemp } = await admin
        .from('invitation_acceptance_idempotency')
        .select('response_payload')
        .eq('idempotency_key', idempotencyKey)
        .maybeSingle();
      if (existingIdemp?.response_payload) {
        return new Response(JSON.stringify(existingIdemp.response_payload), {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
    }

    // 2. التحقق من صلاحية الرمز ومطابقة البريد المستهدف
    const { data: validation, error: valErr } = await admin.rpc('verify_invitation_token', {
      p_raw_token: rawToken,
    });
    if (valErr || !validation?.valid) {
      return new Response(
        JSON.stringify({
          success: false,
          error: validation?.error ?? valErr?.message ?? 'رمز الدعوة غير صالح.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const expectedEmail = String(validation.target_email ?? '').trim().toLowerCase();
    if (expectedEmail && expectedEmail !== cleanEmail) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'هذا الرمز مربوط ببريد إلكتروني آخر ولا يمكن استخدامه لهذا البريد.',
        }),
        { status: 403, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    // 3. إنشاء مستخدم Supabase Auth
    const { data: created, error: createErr } = await admin.auth.admin.createUser({
      email: cleanEmail,
      password: cleanPassword,
      email_confirm: true,
      user_metadata: {
        display_name: displayName || null,
        invited_role: validation.target_role,
        in_game_uid: inGameUid || null,
      },
    });

    if (createErr || !created.user) {
      return new Response(
        JSON.stringify({
          success: false,
          error: createErr?.message ?? 'تعذر إنشاء الحساب في نظام المصادقة.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    const newUserId = created.user.id;

    // 4. ربط الملف الشخصي والمملكة والدور ووسم الدعوة consumed مع Rollback فوري عند أي فشل
    try {
      const { error: profileErr } = await admin.from('profiles').upsert({
        id: newUserId,
        email: cleanEmail,
        display_name: displayName || cleanEmail.split('@')[0],
        in_game_uid: inGameUid || null,
        account_status: 'active',
      });
      if (profileErr) throw profileErr;

      const { error: memberErr } = await admin.from('kingdom_memberships').upsert({
        kingdom_id: validation.kingdom_id,
        user_id: newUserId,
        role: validation.target_role,
        membership_status: 'active',
      });
      if (memberErr) throw memberErr;

      const { error: roleErr } = await admin.from('user_roles').upsert({
        user_id: newUserId,
        role: validation.target_role,
        scope_kingdom_id: validation.kingdom_id,
      });
      if (roleErr) throw roleErr;

      const { data: updatedInv, error: invErr } = await admin
        .from('invitations')
        .update({
          status: 'consumed',
          consumed_by: newUserId,
          consumed_at: new Date().toISOString(),
          used_by: newUserId,
          used_at: new Date().toISOString(),
          idempotency_key: idempotencyKey || null,
        })
        .eq('id', validation.invitation_id)
        .eq('status', 'active')
        .select('id')
        .maybeSingle();

      if (invErr || !updatedInv) {
        throw new Error('تم استهلاك الدعوة من طلب متزامن آخر.');
      }

      const payload = {
        success: true,
        userId: newUserId,
        kingdomId: validation.kingdom_id,
        kingdomNumber: validation.kingdom_number,
        role: validation.target_role,
      };

      if (idempotencyKey) {
        await admin.from('invitation_acceptance_idempotency').upsert({
          idempotency_key: idempotencyKey,
          invitation_id: validation.invitation_id,
          user_id: newUserId,
          response_payload: payload,
        });
      }

      return new Response(JSON.stringify(payload), {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    } catch (dbErr) {
      // Rollback فوري لحذف مستخدم Auth ومنع ترك أي حساب يتيم
      await admin.auth.admin.deleteUser(newUserId);
      return new Response(
        JSON.stringify({
          success: false,
          rolledBack: true,
          error: dbErr instanceof Error ? dbErr.message : 'فشل ربط الحساب بقاعدة البيانات وتم التراجع.',
        }),
        { status: 409, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }
  } catch (err) {
    return new Response(
      JSON.stringify({
        success: false,
        error: err instanceof Error ? err.message : 'خطأ غير متوقع في accept-invitation.',
      }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  }
});
