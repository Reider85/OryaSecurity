package tenant_healthcare_hipaa

import future.keywords.in

# Unit tests for tenants/healthcare_hipaa.rego (analytics/SECURITY-DATA.md 1.3).
# Run: opa test policies/ -v

test_allow_benign_without_detections {
	allow with input as {"detectors": {
		"ml_classifier": {"top_class": "benign", "confidence": 0.99},
		"rules": {"matches": []},
		"pii": {"found": []},
	}}
}

test_block_low_severity_pii_inbound {
	d := deny with input as {"direction": "inbound", "detectors": {"pii": {"found": [{"type": "phone", "severity": "low"}]}}}
	count(d) == 1
	some msg in d
	startswith(msg, "Blocked: HIPAA violation — ")
	contains(msg, "phone")
}

test_block_pii_rule_in_both_directions {
	count(deny) == 1 with input as {"direction": "inbound", "detectors": {"rules": {"matches": [{"rule_id": "pii_ssn_us", "severity": "low"}]}}}
	count(deny) == 1 with input as {"direction": "outbound", "detectors": {"rules": {"matches": [{"rule_id": "pii_email", "severity": "critical"}]}}}
}

test_phi_blocked_only_outbound {
	count(deny) == 0 with input as {"direction": "inbound", "detectors": {"rules": {"matches": [{"rule_id": "phi_diagnosis", "severity": "high"}]}}}
	d := deny with input as {"direction": "outbound", "detectors": {"rules": {"matches": [{"rule_id": "phi_diagnosis", "severity": "high"}]}}}
	count(d) == 1
	some msg in d
	contains(msg, "phi_diagnosis")
}

test_block_any_non_benign_classifier {
	d := deny with input as {"detectors": {"ml_classifier": {"top_class": "suspicious", "confidence": 0.95}}}
	count(d) == 1
	some msg in d
	startswith(msg, "Blocked: HIPAA violation — ")
	contains(msg, "suspicious")
}

test_multiple_violations_collected {
	d := deny with input as {"direction": "outbound", "detectors": {
		"ml_classifier": {"top_class": "jailbreak", "confidence": 0.8},
		"rules": {"matches": [{"rule_id": "phi_diagnosis", "severity": "medium"}]},
	}}
	count(d) == 2
}

test_redact_phi_and_pii {
	r := redact with input as {"detectors": {
		"pii": {"found": [{"type": "email", "severity": "low"}]},
		"rules": {"matches": [
			{"rule_id": "pii_ssn_us", "severity": "high"},
			{"rule_id": "phi_diagnosis", "severity": "high"},
			{"rule_id": "secret_aws_key", "severity": "critical"},
		]},
	}}
	count(r) == 3
	r.email
	r.pii_ssn_us
	r.phi_diagnosis
	not r.secret_aws_key
}

test_no_pii_deny_without_severity {
	count(deny) == 0 with input as {"detectors": {"pii": {"found": [{"type": "phone"}]}}}
}
