abstract class GraphData {
  const GraphData({
    required this.created,
    required this.value,
    required this.unit,
    this.bucketDate,
  });

  final DateTime created;
  final double value;
  final String unit;
  final DateTime? bucketDate;
  DateTime get displayDate => bucketDate ?? created;
}
