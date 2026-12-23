.PHONY: verify

verify:
	npm test
	$(MAKE) -C app test
	cd app && swift format lint --strict --recursive Sources Tests Package.swift
