.PHONY: test test-syntax test-pure

test:
	nvim --headless -u tests/minimal_init.lua -c "lua require('tests.run')" -c qa

test-syntax:
	find lua plugin tests -name '*.lua' -print0 | xargs -0 -n1 texlua --luaconly -p

test-pure:
	texlua --luaonly tests/pure.lua
