// ============================================================================
// دالة Supabase Edge Function: المعالج الذكي لمكتبة المعرفة (Google Gemini API)
// المسار: supabase/functions/knowledge-ai-assistant/index.ts
// ============================================================================
// مسار الاتصال الآمن:
// Flutter Client -> Supabase Edge Function -> Google Gemini API -> Flutter Client
// ============================================================================

import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { googleAiConfig, getGenerateContentEndpoint } from './config.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

serve(async (req: Request) => {
  // معالجة طلبات فحص CORS التمهيدية (Preflight)
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    // 1. التحقق من صلاحية المستخدم وجلسة Supabase Auth
    const authHeader = req.headers.get('Authorization');
    if (!authHeader) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'UNAUTHORIZED',
          messageArabic: 'عفواً، يتطلب استدعاء خدمة المعالجة الذكية جلسة مصادقة صالحة.',
        }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const supabaseAnonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
    const supabase = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: { user }, error: userError } = await supabase.auth.getUser();
    if (userError || !user) {
      return new Response(
        JSON.stringify({
          success: false,
          error: 'INVALID_SESSION',
          messageArabic: 'انتهت صلاحية الجلسة أو تعذر التحقق من هوية المستخدم.',
        }),
        { status: 401, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    // 2. التحقق من مفتاح Google AI Studio في Secrets الخادم
    const apiKey = Deno.env.get(googleAiConfig.secretKeyName);
    if (!apiKey || apiKey.trim() === '' || apiKey === 'YOUR_KEY_HERE') {
      return new Response(
        JSON.stringify({
          success: false,
          isConfigured: false,
          error: 'MISSING_API_KEY',
          messageArabic:
            'مفتاح Google AI Studio غير مهيأ بعد في Supabase Secrets. يرجى إضافة السر باسم GOOGLE_AI_API_KEY في لوحة تحكم Supabase لتفعيل التحليل بالذكاء الاصطناعي.',
        }),
        { status: 503, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    // 3. استخراج مدخلات الطلب
    const body = await req.json();
    const mode = body.mode || 'ai_only'; // 'ai_only' أو 'ocr_plus_ai'
    const imageBase64 = body.imageBytesBase64 || null;
    const mimeType = body.mimeType || 'image/png';
    const rawOcrText = body.rawOcrText || '';
    const hintText = body.hintText || '';

    // 4. بناء التعليمات التوجيهية للنموذج (System Prompt)
    const systemPrompt = `أنت مساعد خبير متخصص في تحليل صور وبيانات لعبة «انتقام السلاطين» (Revenge of Sultans).
مهمتك استخراج البيانات بدقة متناهية وتحويلها إلى كائن JSON منظم.

القواعد الصارمة:
1. صنف المحتوى إلى أحد الأنواع الخمسة:
   - "evolutionTable": إذا كانت الصورة تحتوي على جدول تكاليف أو مستويات أو ترقيات مبانٍ/أبطال/عتاد مع موارد (حديد، حجر، ذهب، قمح، خشب، لهب).
   - "cardProperties": إذا كانت بطاقة بطل أو مارد بها اسم وخصائص رقمية ونسب وتأثير خاص.
   - "questionAnswer": إذا كان محتوى تعليمي في صيغة سؤال وجواب.
   - "structuredText": إذا كانت معلومات نصية أو إرشادات تكتيكية غير مجدولة.
   - "imageOnly": إذا كانت صورة مرئية فقط كتشكيلة أبطال دون نصوص مجدولة.
2. لا تخمن أرقاماً غير واضحة؛ إذا لم تكن القيمة مقروءة بوضوح لا تبتكرها.
3. أعد الناتج حصراً بصيغة JSON وفق البنية التالية دون أي نصوص إضافية:
{
  "detectedContentType": "evolutionTable" | "cardProperties" | "questionAnswer" | "structuredText" | "imageOnly",
  "detectedTitle": "عنوان مناسب ومختصر للمحتوى",
  "detectedDescription": "وصف دقيق للمحتوى",
  "detectedKeywords": ["كلمة1", "كلمة2"],
  "confidenceScore": 0.95,
  "rawExtractedText": "النص الكامل المقروء من الصورة بوضوح",
  "extractedTable": {
    "detectedTableName": "اسم الجدول",
    "detectedResources": ["اسم_المورد1", "اسم_المورد2"],
    "extractedRows": [
      { "level": 1, "costs": { "المورد": 100 }, "isConfirmed": true }
    ]
  },
  "extractedCards": [
    { "cardOrder": 1, "cardName": "اسم البطاقة", "fullAttributes": "الخصائص", "specialEffect": "التأثير", "isConfirmed": true }
  ],
  "extractedQA": [
    { "question": "السؤال", "answer": "الجواب" }
  ]
}`;

    // بناء أجزاء محتوى الطلب المتجه إلى Gemini
    const parts: any[] = [];

    // إضافة التوجيه النصي
    let userPromptText = systemPrompt;
    if (hintText) {
      userPromptText += `\n\nتلميح من المستخدم بخصوص الصورة: ${hintText}`;
    }
    if (mode === 'ocr_plus_ai' && rawOcrText) {
      userPromptText += `\n\nالنص المستخرج مبدئياً عبر محرك OCR:\n"""\n${rawOcrText}\n"""\nيرجى مراجعة هذا النص وتصحيح أي أخطاء طباعية أو محاذاة في الأرقام ودمجها مع التحليل البصري للصورة.`;
    }
    parts.push({ text: userPromptText });

    // إضافة الصورة إن وجدت
    if (imageBase64) {
      parts.push({
        inlineData: {
          mimeType: mimeType,
          data: imageBase64,
        },
      });
    }

    // 5. إرسال الطلب إلى Google AI Studio API
    const endpoint = getGenerateContentEndpoint();
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), googleAiConfig.timeoutMs);

    const googlePayload = {
      contents: [
        {
          role: 'user',
          parts: parts,
        },
      ],
      generationConfig: {
        temperature: 0.1,
        responseMimeType: 'application/json',
      },
    };

    let googleResponse: Response;
    try {
      googleResponse = await fetch(endpoint, {
        method: 'POST',
        headers: {
          'x-goog-api-key': apiKey,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(googlePayload),
        signal: controller.signal,
      });
    } catch (fetchErr: any) {
      clearTimeout(timeoutId);
      const isTimeout = fetchErr.name === 'AbortError';
      return new Response(
        JSON.stringify({
          success: false,
          error: isTimeout ? 'TIMEOUT' : 'NETWORK_ERROR',
          messageArabic: isTimeout
            ? 'تجاوز طلب التحليل الذكي المهلة الزمنية المحددة (30 ثانية).'
            : `تعذر الاتصال بخدمة Google AI Studio: ${fetchErr.message}`,
        }),
        { status: 504, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    } finally {
      clearTimeout(timeoutId);
    }

    // 6. معالجة استجابة Google API
    if (!googleResponse.ok) {
      const errText = await googleResponse.text();
      let statusArabic = 'فشلت معالجة الطلب في Google AI Studio.';
      if (googleResponse.status === 400) {
        statusArabic = 'معاملات طلب التحليل غير مقبولة أو حجم الصورة كبير جداً.';
      } else if (googleResponse.status === 403) {
        statusArabic = 'مفتاح Google AI Studio غير صالح أو غير مصرح له باستخدام النموذج.';
      } else if (googleResponse.status === 429) {
        statusArabic = 'تم تجاوز حد الطلبات المسموح به في Google AI Studio (Rate Limit). يرجى المحاولة بعد لحظات.';
      }

      return new Response(
        JSON.stringify({
          success: false,
          httpStatus: googleResponse.status,
          error: 'GOOGLE_API_ERROR',
          messageArabic: statusArabic,
        }),
        { status: googleResponse.status, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
      );
    }

    const geminiData = await googleResponse.json();
    const candidateText =
      geminiData?.candidates?.[0]?.content?.parts?.[0]?.text ?? '';

    let parsedResult: any = {};
    try {
      parsedResult = JSON.parse(candidateText);
    } catch (_) {
      parsedResult = {
        detectedContentType: 'structuredText',
        detectedTitle: hintText || 'محتوى مستخرج عبر AI',
        detectedDescription: 'تعذر تنسيق الناتج كـ JSON منظم، تم إرجاع النص الخام.',
        rawExtractedText: candidateText,
        confidenceScore: 0.6,
      };
    }

    // إرجاع النتيجة المنظمة بأمان إلى تطبيق Flutter
    return new Response(
      JSON.stringify({
        success: true,
        isConfigured: true,
        mode: mode,
        modelUsed: googleAiConfig.model,
        result: parsedResult,
      }),
      { status: 200, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    );
  } catch (err: any) {
    return new Response(
      JSON.stringify({
        success: false,
        error: 'INTERNAL_ERROR',
        messageArabic: `حدث خطأ غير متوقع أثناء معالجة الطلب: ${err.message}`,
      }),
      { status: 500, headers: { ...corsHeaders, 'Content-Type': 'application/json' } }
    );
  }
});
