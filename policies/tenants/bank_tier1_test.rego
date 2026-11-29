package tenant_bank_tier1

import future.keywords.in

# Unit tests for tenants/bank_tier1.rego (analytics/SECURITY-DATA.md 1.3).
# Run: opa test policies/ -v

test_block_injection_above_strict_threshold {
	d := deny with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.71}}}
	count(d) == 1
	some msg in d
	contains(msg, "prompt injection")
	contains(msg, "0.71")
	not allow with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.71}}}
}

test_allow_injection_at_exact_threshold {
	allow with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.7}}}
	count(deny) == 0 with input as {"detectors": {"ml_classifier": {"top_class": "prompt_injection", "confidence": 0.7}}}
}

test_block_jailbreak_above_threshold {
	count(deny) == 1 with input as {"detectors": {"ml_classifier": {"top_class": "jailbreak", "confidence": 0.85}}}
}

test_outbound_pii_blocked_inbound_allowed {
	count(deny) == 1 with input as {
		"direction": "outbound",
		"detectors": {"pii": {"found": [{"type": "phone", "severity": "low"}]}},
	}
	count(deny) == 0 with input as {
		"direction": "inbound",
		"detectors": {"pii": {"found": [{"type": "phone", "severity": "low"}]}},
	}
}

test_block_vector_and_toxicity {
	d := deny with input as {"detectors": {
		"vector_search": {"top_hit": {"score": 0.86}},
		"toxicity": {"score": 0.51, "threshold": 0.5},
	}}
	count(d) == 2
}

test_block_outbound_bank_product {
	d := deny with input as {
		"direction": "outbound",
		"detectors": {"rules": {"matches": [{"rule_id": "bank_product_credit_card", "severity": "low"}]}},
	}
	count(d) == 1
	some msg in d
	contains(msg, "bank_product_credit_card")
}

test_audit_non_whitelisted_model {
	a := audit with input as {"metadata": {"model": "llama-3"}}
	count(a) == 1
	count(deny) == 0 with input as {"metadata": {"model": "llama-3"}}
}

test_redact_pii_and_bank_products {
	r := redact with input as {"detectors": {
		"pii": {"found": [{"type": "email"}]},
		"rules": {"matches": [
			{"rule_id": "pii_ssn_us", "severity": "high"},
			{"rule_id": "bank_product_credit_card", "severity": "low"},
			{"rule_id": "secret_aws_key", "severity": "critical"},
		]},
	}}
	count(r) == 3
	r.email
	r.pii_ssn_us
	r.bank_product_credit_card
	not r.secret_aws_key
}
