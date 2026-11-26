/// Տվյալների բազայի սխալ՝ օգտատիրոջը ցույց տալու պատրաստ հաղորդագրությամբ։
///
/// Տեխնիկական պատճառը պահվում է [cause]-ում՝ լոգերի համար, իսկ [message]-ը
/// հայերեն կարճ տեքստ է, որը ցուցադրվում է էկրանին։
class StorageException implements Exception {
  const StorageException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => message;
}
