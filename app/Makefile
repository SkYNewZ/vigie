APP := build/Vigie.app
REPO := $(abspath ..)
NODE = $(shell node -p process.execPath)
TESTING_PLUGINS := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

.PHONY: app run test shots check install clean

app:
	@node -e 'require("node:sqlite")' 2>/dev/null || { echo 'Vigie needs Node.js 22.13 or later in PATH' >&2; exit 1; }
	swift build -c release --product Vigie
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp .build/release/Vigie $(APP)/Contents/MacOS/
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace VigieRepo -string "$(REPO)" $(APP)/Contents/Info.plist
	plutil -replace VigieNode -string "$(NODE)" $(APP)/Contents/Info.plist
	codesign --force -s - $(APP)
	codesign --verify $(APP)

run: app
	open $(APP)

test:
	# -plugin-path: with CLT only, the Testing macro plugin is sometimes not loaded on a clean build.
	swift test -Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS)

install: app
	pkill -f 'Vigie\.app/Contents/MacOS/Vigie$$' || true
	while pgrep -f 'Vigie\.app/Contents/MacOS/Vigie$$' >/dev/null; do sleep 0.2; done
	rm -rf /Applications/Vigie.app
	ditto $(APP) /Applications/Vigie.app
	open /Applications/Vigie.app

clean:
	rm -rf .build build

shots: app
	$(APP)/Contents/MacOS/Vigie --render shots

check: app
	$(APP)/Contents/MacOS/Vigie --check
