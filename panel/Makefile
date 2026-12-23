APP := build/Vigie.app
REPO := $(abspath ..)
TESTING_PLUGINS := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

.PHONY: app run test install clean

app:
	swift build -c release --product Vigie
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp .build/release/Vigie $(APP)/Contents/MacOS/
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace VigieRepo -string "$(REPO)" $(APP)/Contents/Info.plist
	codesign --force -s - $(APP)
	codesign --verify $(APP)

run: app
	open $(APP)

test:
	# -plugin-path: with CLT only, the Testing macro plugin is sometimes not loaded on a clean build.
	swift test -Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS)

install: app
	pkill -x Vigie || true
	rm -rf /Applications/Vigie.app
	cp -R $(APP) /Applications/
	open /Applications/Vigie.app

clean:
	rm -rf .build build
