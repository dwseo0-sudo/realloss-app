class ConsentTerm {
  final String code;
  final String title;
  final String content;
  final bool required;

  ConsentTerm({
    required this.code,
    required this.title,
    required this.content,
    required this.required,
  });

  factory ConsentTerm.fromJson(Map<String, dynamic> json) {
    return ConsentTerm(
      code: json['code'] as String,
      title: json['title'] as String,
      content: json['content'] as String,
      required: json['required'] as bool,
    );
  }
}
