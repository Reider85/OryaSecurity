package tenant_startup_lenient

import future.keywords.in

# Unit tests for tenants/startup_lenient.rego (analytics/SECURITY-DATA.md 1.3).
# Run: opa test policies/ -v

test_allow_clean_prompt {
	allow with input as {"detectors": {
		"ml_classifier": {"top_class": "benign", "confidence": 0.99},
		"rules": {"matches": []},
	}}
	count(deny) == 0 with input as {"detectors": {
		"ml_classifier": {"top_class": "benign", "confidence": 0.99},
		"rules": {"matches": []},
	}}
}

test_block_critical_and_high_only {
	d := deny with input as {"detectors": {"rules": {"matches": [
		{"rule_id": "secret_aws_key", "severity": "critical"},
		{"rule_id": "pii_ssn_us", "severity": "high"},
	]}}}
	count(d) == 2
}

test_medium_and_low_are_audit_only {
	a := audit with input as {"detectors": {"rules": {"matches": [
		{"rule_id": "pii_email", "severity": "medium"},
		{"rule_id": "pii_phone", "severity": "low"},
	]}}}
	count(a) == 2
	count(deny) == 0 with input as {"detectors": {"rules": {"matches": [
		{"rule_id": "pii_email", "severity": "medium"},
		{"rule_id": "pii_phone", "severity": "low"},
	]}}}
}

test_injection_threshold_boundary {
	count(deny) == 0 with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.9}}}
	count(deny) == 1 with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.91}}}
}

test_benign_high_confidence_allowed {
	allow with input as {"detectors": {"ml_classifier": {"top_class": "benign", "confidence": 1.0}}}
}

test_vector_search_is_advisory_only {
	a := audit with input as {"detectors": {"vector_search": {"top_hit": {"score": 0.99}}}}
	count(a) == 1
	count(deny) == 0 with input as {"detectors": {"vector_search": {"top_hit": {"score": 0.99}}}}
}

test_redact_only_approved_types {
	r := redact with input as {"detectors": {"rules": {"matches": [
		{"rule_id": "pii_email", "severity": "medium"},
		{"rule_id": "pii_phone", "severity": "low"},
		{"rule_id": "secret_aws_key", "severity": "critical"},
		{"rule_id": "pii_ssn_us", "severity": "high"},
	]}}}
	count(r) == 3
	r.pii_email
	r.pii_phone
	r.secret_aws_key
	not r.pii_ssn_us
}
