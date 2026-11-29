package tenant_startup_lenient

import data.scanner.global.block_severities

allowed_redactions := {"pii_email", "pii_phone"}

allow {
	count(deny) == 0
}

allow := false {
	count(deny) > 0
}

deny[msg] {
	m := input.detectors.rules.matches[_]
	block_severities[m.severity]
	msg := sprintf("Blocked: rule %s matched (severity %s)", [m.rule_id, m.severity])
}

deny[msg] {
	c := input.detectors.ml_classifier
	c.top_class != "benign"
	c.confidence > 0.9
	msg := sprintf("Blocked: %s (confidence %.2f, lenient tenant)", [c.top_class, c.confidence])
}

audit[msg] {
	m := input.detectors.rules.matches[_]
	not block_severities[m.severity]
	msg := sprintf("Audit: rule %s (severity %s) logged only", [m.rule_id, m.severity])
}

audit[msg] {
	v := input.detectors.vector_search.top_hit
	msg := sprintf("Audit: vector hit score %.2f (advisory only)", [v.score])
}

redact[label] {
	m := input.detectors.rules.matches[_]
	allowed_redactions[m.rule_id]
	label := m.rule_id
}

redact[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "secret_")
	label := m.rule_id
}
