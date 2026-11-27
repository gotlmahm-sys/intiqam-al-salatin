import 'dart:collection';

import 'package:flutter/foundation.dart';

/// حالة التحقق من تقييد معدل طلبات اللاعب (Rate Limiting)
@immutable
class RateLimitStatus {
  final bool isAllowed;
  final int remainingRequests;
  final int maxRequestsPerMinute;
  final int retryAfterSeconds;
  final String messageArabic;

  const RateLimitStatus({
    required this.isAllowed,
    required this.remainingRequests,
    required this.maxRequestsPerMinute,
    required this.retryAfterSeconds,
    required this.messageArabic,
  });

  static const RateLimitStatus allowed = RateLimitStatus(
    isAllowed: true,
    remainingRequests: 50,
    maxRequestsPerMinute: 50,
    retryAfterSeconds: 0,
    messageArabic: 'مسموح بالطلب',
  );
}

/// خدمة تقييد معدل طلبات اللاعبين (بحد أقصى 50 طلباً في الدقيقة)
class KnowledgeRateLimiter {
  static final KnowledgeRateLimiter _instance =
      KnowledgeRateLimiter._internal();
  factory KnowledgeRateLimiter() => _instance;
  KnowledgeRateLimiter._internal();

  static const int maxRequestsPerMinute = 50;
  static const Duration windowDuration = Duration(minutes: 1);

  // تخزين توقيتات الطلبات لكل لاعب (playerId -> List of timestamps)
  final Map<String, List<DateTime>> _requestLogs = {};

  /// التحقق من صلاحية تنفيذ الطلب وتسجيله إن كان مسموحاً
  RateLimitStatus checkAndRecord(String playerId) {
    final now = DateTime.now();
    final cutoff = now.subtract(windowDuration);

    final timestamps = _requestLogs.putIfAbsent(playerId, () => []);
    // إزالة الطلبات الأقدم من دقيقة
    timestamps.removeWhere((t) => t.isBefore(cutoff));

    if (timestamps.length >= maxRequestsPerMinute) {
      final oldestInWindow = timestamps.first;
      final retryAfter =
          windowDuration.inSeconds - now.difference(oldestInWindow).inSeconds;
      final effectiveRetry = retryAfter > 0 ? retryAfter : 1;

      return RateLimitStatus(
        isAllowed: false,
        remainingRequests: 0,
        maxRequestsPerMinute: maxRequestsPerMinute,
        retryAfterSeconds: effectiveRetry,
        messageArabic:
            'تم تجاوز الحد المسموح به للطلبات (50 طلباً/دقيقة). يرجى الانتظار $effectiveRetry ثانية قبل المحاولة مجدداً.',
      );
    }

    // تسجيل الطلب الجديد
    timestamps.add(now);
    final remaining = maxRequestsPerMinute - timestamps.length;

    return RateLimitStatus(
      isAllowed: true,
      remainingRequests: remaining,
      maxRequestsPerMinute: maxRequestsPerMinute,
      retryAfterSeconds: 0,
      messageArabic: 'طلب مصرح به (متبقي $remaining طلب في الدقيقة الحالية)',
    );
  }

  /// إعادة تعيين سجلات لاعب (مفيد للاختبارات)
  void reset(String playerId) {
    _requestLogs.remove(playerId);
  }

  /// تصفير كامل السجلات
  void resetAll() {
    _requestLogs.clear();
  }
}

/// عنصر محفوظ في كاش الاستعلامات
class _CacheEntry<T> {
  final T data;
  final int version;
  final DateTime cachedAt;

  _CacheEntry({
    required this.data,
    required this.version,
    required this.cachedAt,
  });
}

/// خدمة التخزين المؤقت للبيانات والصور والطلبات (Knowledge Cache Service)
/// تحفظ نتائج الاستعلامات والصور طالما لم يتغير إصدار البيانات
class KnowledgeCacheService {
  static final KnowledgeCacheService _instance =
      KnowledgeCacheService._internal();
  static KnowledgeCacheService get instance => _instance;
  factory KnowledgeCacheService() => _instance;
  KnowledgeCacheService._internal();

  Future<void> clearCache() async => clearAll();

  // كاش الاستعلامات والطلبات
  final Map<String, _CacheEntry<dynamic>> _queryCache = HashMap();

  // كاش الصور لسرعة المعاينة دون إعادة التحميل
  final Map<String, _CacheEntry<Uint8List>> _imageCache = HashMap();

  /// جلب نتيجة طلب من الكاش إذا تطابق الإصدار
  T? getCachedResult<T>({
    required String cacheKey,
    required int expectedVersion,
  }) {
    final entry = _queryCache[cacheKey];
    if (entry == null) return null;

    // التحقق من صلاحية الإصدار
    if (entry.version != expectedVersion) {
      _queryCache.remove(cacheKey);
      return null;
    }

    return entry.data as T?;
  }

  /// دالة مساعدة سريعة لجلب نتيجة استعلام
  T? getCachedQueryResult<T>(String key, int version) {
    return getCachedResult<T>(cacheKey: key, expectedVersion: version);
  }

  /// دالة مساعدة سريعة لحفظ نتيجة استعلام
  void cacheQueryResult<T>(String key, int version, T data) {
    cacheResult<T>(cacheKey: key, data: data, version: version);
  }

  /// حفظ نتيجة طلب في الكاش مع الإصدار
  void cacheResult<T>({
    required String cacheKey,
    required T data,
    required int version,
  }) {
    _queryCache[cacheKey] = _CacheEntry<T>(
      data: data,
      version: version,
      cachedAt: DateTime.now(),
    );
  }

  /// جلب بايتات الصورة من الكاش
  Uint8List? getCachedImage({
    required String imageId,
    required int expectedVersion,
  }) {
    final entry = _imageCache[imageId];
    if (entry == null) return null;

    if (entry.version != expectedVersion) {
      _imageCache.remove(imageId);
      return null;
    }

    return entry.data;
  }

  /// حفظ بايتات الصورة في الكاش
  void cacheImage({
    required String imageId,
    required Uint8List bytes,
    required int version,
  }) {
    _imageCache[imageId] = _CacheEntry<Uint8List>(
      data: bytes,
      version: version,
      cachedAt: DateTime.now(),
    );
  }

  /// إبطال كاش عنصر عند تحديثه
  void invalidateItem(String itemId) {
    _queryCache.removeWhere((k, _) => k.contains(itemId));
    _imageCache.remove(itemId);
  }

  /// مسح كامل الكاش
  void clearAll() {
    _queryCache.clear();
    _imageCache.clear();
  }
}
