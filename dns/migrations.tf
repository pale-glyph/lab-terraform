moved {
  from = aws_route53_record.paleglyph_lab
  to   = aws_route53_record.records["lab"]
}

moved {
  from = aws_route53_record.paleglyph_wildcard_lab
  to   = aws_route53_record.records["wildcard_lab"]
}

moved {
  from = aws_route53_record.paleglyph_wildcard_lab_2
  to   = aws_route53_record.records["wildcard_lab_2"]
}