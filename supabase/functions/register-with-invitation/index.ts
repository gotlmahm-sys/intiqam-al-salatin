import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const { rawCode, email, password, displayName, inGameUid } = await req.json();
    const cleanCode = String(rawCode ?? '').trim();
    const cleanEmail = String(email ?? '').trim().toLowerCase();
    const cleanPassword = String(password ?? '');
    const cleanGameUid = String(inGameUid ?? '').trim();

    if (!cleanCode || !cleanEmail || cleanPassword.length < 6) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'البيانات غير مكتملة: يلزم كود الدعوة والبريد الإلكتروني وكلمة مرور من 6 أحرف على الأقل.',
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

    // 1. التحقق المسبق من صلاحية الكود قبل إنشاء أي حساب في Auth
    const { data: validation, error: valErr } = await admin.rpc(
      'validate_invitation_code',
      { p_raw_code: cleanCode },
    );
    if (valErr || !validation?.valid) {
      return new Response(
        JSON.stringify({
          success: false,
          error: validation?.error ?? valErr?.message ?? 'رمز الدعوة غير صالح.',
        }),
        { status: 400, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    if (cleanGameUid) {
      const { data: existingUid, error: uidErr } = await admin
        .from('profiles')
        .select('id')
        .ilike('in_game_uid', cleanGameUid)
        .limit(1);
      if (uidErr) {
        return new Response(
          JSON.stringify({ success: false, error: 'تعذر التحقق من Game UID.' }),
          { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
        );
      }
      if (existingUid && existingUid.length > 0) {
        return new Response(
          JSON.stringify({
            success: false,
            requiresReview: true,
            error: 'Game UID مستخدم بالفعل بحساب آخر. تم تعليق الربط للمراجعة وإشعار Owner.',
          }),
          { status: 409, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
        );
      }
    }

    // 2. إنشاء حساب Supabase Auth (كلمة المرور تُدار بالكامل داخل Supabase Auth)
    const { data: created, error: createErr } = await admin.auth.admin.createUser({
      email: cleanEmail,
      password: cleanPassword,
      email_confirm: true,
      user_metadata: {
        display_name: displayName ?? null,
        invited_role: validation.target_role,
        in_game_uid: cleanGameUid || null,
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

    // 3. استهلاك الكود ذرياً بقفل FOR UPDATE وربط المستخدم بالمملكة والدور
    const { data: redeemed, error: redeemErr } = await admin.rpc(
      'redeem_invitation_for_user',
      { p_raw_code: cleanCode, p_user_id: newUserId },
    );

    if (redeemErr || !redeemed?.success) {
      // تعويض فشل الخطوة الثانية: حذف الحساب اليتيم من auth.users لمنع بقاء حساب غير مكتمل
      await admin.auth.admin.deleteUser(newUserId);
      return new Response(
        JSON.stringify({
          success: false,
          error: redeemErr?.message ?? 'فشل ربط الكود بالمملكة وتم التراجع عن إنشاء الحساب بأمان.',
        }),
        { status: 409, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
      );
    }

    return new Response(
      JSON.stringify({
        success: true,
        userId: newUserId,
        role: redeemed.role,
        kingdomId: redeemed.kingdom_id,
        kingdomNumber: redeemed.kingdom_number,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  } catch (err) {
    return new Response(
      JSON.stringify({ success: false, error: String(err) }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } },
    );
  }
});
