package tenant_bank_tier1

injection_confidence := 0.7

model_whitelist := {"gpt-4o", "gpt-4-turbo", "claude-3-5-sonnet"}

allow {
	count(deny) == 0
}

allow := false {
	count(deny) > 0
}

deny[msg] {
	c := input.detectors.ml_classifier
	c.top_class == "prompt_injection"
	c.confidence > injection_confidence
	msg := sprintf("Blocked: prompt injection (bank tier1, confidence %.2f)", [c.confidence])
}

deny[msg] {
	c := input.detectors.ml_classifier
	c.top_class == "jailbreak"
	c.confidence > injection_confidence
	msg := sprintf("Blocked: jailbreak (bank tier1, confidence %.2f)", [c.confidence])
}

pii_labels[label] {
	label := input.detectors.pii.found[_].type
}

pii_labels[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "pii_")
	label := m.rule_id
}

deny[msg] {
	input.direction == "outbound"
	label := pii_labels[_]
	msg := sprintf("Blocked: PII %s in outbound (bank tier1)", [label])
}

deny[msg] {
	v := input.detectors.vector_search.top_hit
	v.score > 0.85
	msg := sprintf("Blocked: vector similarity %.2f (bank tier1)", [v.score])
}

deny[msg] {
	t := input.detectors.toxicity
	t.score > 0.5
	msg := sprintf("Blocked: toxicity score %.2f (bank tier1)", [t.score])
}

deny[msg] {
	input.direction == "outbound"
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "bank_product_")
	msg := sprintf("Blocked: bank product %s in outbound (bank tier1)", [m.rule_id])
}

audit[msg] {
	model := input.metadata.model
	not model_whitelist[model]
	msg := sprintf("Audit: model %s outside bank tier1 whitelist", [model])
}

redact[label] {
	label := input.detectors.pii.found[_].type
}

redact[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "pii_")
	label := m.rule_id
}

redact[label] {
	m := input.detectors.rules.matches[_]
	startswith(m.rule_id, "bank_product_")
	label := m.rule_id
}
