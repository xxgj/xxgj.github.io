HUGO ?= hugo
PORT ?= 1313

.DEFAULT_GOAL := help
.PHONY: help dev build clean new lc

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-10s %s\n", $$1, $$2}'

dev: ## Preview site locally with drafts enabled (override port with PORT=1314)
	$(HUGO) server -D --port $(PORT)

build: ## Build production site (minified)
	$(HUGO) --minify

clean: ## Remove generated build artifacts
	rm -rf public resources .hugo_build.lock

new: ## Create a new post (usage: make new name=my-post)
	@test -n "$(name)" || (echo "Usage: make new name=my-post" && exit 1)
	$(HUGO) new post/$(name).md

lc: ## Create a new LeetCode post (usage: make lc num=123 [bi=bi])
	$(HUGO) new -k leetcode post/leetcode-$(bi)weekly-$(num).md
