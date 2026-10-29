INSERT INTO public.knowledge_posts (
    id, title, description, publisher_name, category_id, content_type,
    image_storage_path, image_file_name, image_fingerprint,
    status, raw_ocr_text, cards, owner_user_id
) VALUES (
    'test_live_verify_post',
    'منشور فحص الربط السحابي الحي',
    'تجربة حفظ واسترجاع فعلية من Supabase',
    'المالك الرسمي',
    'cat_titan_cards',
    'cardProperties',
    '92233629-69db-4108-938d-997ce146bf9b/test_live_verify_post.png',
    'test_sample_table.png',
    'storage:92233629-69db-4108-938d-997ce146bf9b/test_live_verify_post.png',
    'published',
    'Table: Evolution Flame and Gold',
    '[{"cardNumber": 1, "cardName": "بطاقة الاختبار", "attributes": {"attack": "50%"}}]'::jsonb,
    '92233629-69db-4108-938d-997ce146bf9b'
) ON CONFLICT (id) DO UPDATE SET
    title = EXCLUDED.title,
    raw_ocr_text = EXCLUDED.raw_ocr_text,
    updated_at = now();

SELECT id, title, image_storage_path, status, owner_user_id FROM public.knowledge_posts WHERE id = 'test_live_verify_post';
