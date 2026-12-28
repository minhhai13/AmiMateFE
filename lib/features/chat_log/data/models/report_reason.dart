/// [code] là giá trị máy chủ hiểu.
enum ReportReason {
  hate('HATE', 'Xúc phạm, thù ghét'),
  sexual('SEXUAL', 'Tình dục, nhạy cảm'),
  dangerous('DANGEROUS', 'Bạo lực, nguy hiểm'),
  misleading('MISLEADING', 'Sai sự thật, gây hiểu lầm'),
  other('OTHER', 'Lý do khác');

  const ReportReason(this.code, this.label);

  final String code;
  final String label;
}
