// ============================================================================
// إعدادات خدمة Google AI Studio / Gemini الخلفية
// المسار: supabase/functions/knowledge-ai-assistant/config.ts
// ============================================================================
// المراجع الرسمية المعتمدة:
// 1. Google AI Studio REST API Reference: https://ai.google.dev/api/generate-content
// 2. Gemini Models Reference: https://ai.google.dev/models/gemini
// ============================================================================

export interface GoogleAiConfig {
  baseUrl: string;
  apiVersion: string;
  model: string;
  secretKeyName: string;
  timeoutMs: number;
}

/**
 * الإعدادات المركزية لخدمة الذكاء الاصطناعي.
 * يمكن تجاوز أي قيمة عبر متغيرات البيئة (Supabase Secrets / Environment Variables)
 * دون الحاجة إلى تعديل كود واجهات تطبيق Flutter.
 */
export const googleAiConfig: GoogleAiConfig = {
  // 1. عنوان الـ Base URL المعتمد رسمياً لـ Google AI Studio
  baseUrl: Deno.env.get('GOOGLE_AI_BASE_URL') || 'https://generativelanguage.googleapis.com',

  // 2. إصدار الـ API المعتمد لنقاط نهاية توليد المحتوى
  apiVersion: Deno.env.get('GOOGLE_AI_API_VERSION') || 'v1beta',

  // 3. اسم النموذج الفعلي المعتمد لتحليل النصوص والصور المتعددة (Multimodal Vision)
  // القيمة الافتراضية: gemini-1.5-flash (أسرع، يدعم الصور والنصوص، وناتج JSON منظم)
  // يمكن تغييره بسهولة إلى gemini-2.0-flash أو gemini-1.5-pro عبر السر GOOGLE_AI_MODEL
  model: Deno.env.get('GOOGLE_AI_MODEL') || 'gemini-1.5-flash',

  // 4. الاسم الحرفي للمفتاح السري في Supabase Secrets
  secretKeyName: 'GOOGLE_AI_API_KEY',

  // 5. المهلة الزمنية للطلب لتجنب تعليق الاتصال (30 ثانية)
  timeoutMs: 30000,
};

/**
 * إنشاء عنوان نقطة النهاية (Endpoint URL) الفعلي
 */
export function getGenerateContentEndpoint(customModel?: string): string {
  const modelName = customModel || googleAiConfig.model;
  return `${googleAiConfig.baseUrl}/${googleAiConfig.apiVersion}/models/${modelName}:generateContent`;
}
