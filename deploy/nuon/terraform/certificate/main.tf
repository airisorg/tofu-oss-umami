# The HTTPS certificate for Umami's address, umami.<install>.nuon.run: an ACM certificate proved by a DNS record in
# the install's own public zone. ACM renews it by itself for as long as that record stays.

locals {
  domain_name = "umami.${trimsuffix(var.zone_name, ".")}"
}

resource "aws_acm_certificate" "umami" {
  domain_name       = local.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "validation" {
  for_each = {
    for o in aws_acm_certificate.umami.domain_validation_options : o.domain_name => {
      name   = o.resource_record_name
      type   = o.resource_record_type
      record = o.resource_record_value
    }
  }

  zone_id         = var.zone_id
  name            = each.value.name
  type            = each.value.type
  ttl             = 60
  records         = [each.value.record]
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "umami" {
  certificate_arn         = aws_acm_certificate.umami.arn
  validation_record_fqdns = [for r in aws_route53_record.validation : r.fqdn]

  # ACM proves the name only once nuon.run delegates the zone, which Nuon does right after the sandbox. If that has
  # not happened within 30 minutes, fail with ACM's own words rather than wait over an hour.
  timeouts {
    create = "30m"
  }
}
