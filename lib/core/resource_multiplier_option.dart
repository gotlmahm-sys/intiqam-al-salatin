/// خيارات المضاعف المعتمدة للموارد
class ResourceMultiplierOption {
  final String key; // manual | 1 | 10000 | 100000 | 1000000 | 1000000000
  final String label;
  final int factor;
  int get multiplier => factor;

  const ResourceMultiplierOption({
    required this.key,
    required this.label,
    required this.factor,
  });
}
