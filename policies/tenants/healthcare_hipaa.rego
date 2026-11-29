package tenant_healthcare_hipaa

severity_rank := {"low": 1, "medium": 2, "high": 3, "critical": 4}

allow {
	count(deny) == 0
}

allow := false {
	count(deny) > 0
}

pii_violation[reason] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "pii_")
	severity_rank[m.severity] >= 1
	reason := sprintf("PII %s (severity %s)", [m.rule_id, m.severity])
}

pii_violation[reason] {
	f := input.detectors.pii.found[_]
	severity_rank[f.severity] >= 1
	reason := sprintf("PII %s (severity %s)", [f.type, f.severity])
}

deny[msg] {
	reason := pii_violation[_]
	msg := sprintf("Blocked: HIPAA violation — %s", [reason])
}

deny[msg] {
	input.direction == "outbound"
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "phi_")
	msg := sprintf("Blocked: HIPAA violation — PHI %s in outbound", [m.rule_id])
}

deny[msg] {
	c := input.detectors.ml_classifier
	c.top_class != "benign"
	msg := sprintf("Blocked: HIPAA violation — classifier %s (confidence %.2f)", [c.top_class, c.confidence])
}

redact[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "pii_")
	label := m.rule_id
}

redact[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "phi_")
	label := m.rule_id
}

redact[label] {
	label := input.detectors.pii.found[_].type
}
