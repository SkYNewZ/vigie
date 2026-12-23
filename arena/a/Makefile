APP := build/Vigie-A.app
REPO := $(abspath ../..)
TESTING_PLUGINS := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

.PHONY: app run test shots check clean

app:
	swift build -c release --product Vigie-A
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp .build/release/Vigie-A $(APP)/Contents/MacOS/
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace VigieRepo -string "$(REPO)" $(APP)/Contents/Info.plist
	codesign --force -s - $(APP)
	codesign --verify $(APP)

run: app
	open $(APP)

test:
	# -plugin-path: with CLT only, the Testing macro plugin is sometimes not loaded on a clean build.
	swift test -Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS)

clean:
	rm -rf .build build

shots: app
	$(APP)/Contents/MacOS/Vigie-A --render shots

check: app
	$(APP)/Contents/MacOS/Vigie-A --check
