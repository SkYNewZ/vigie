APP := build/Vigie-C.app
REPO := $(abspath ../..)
TESTING_PLUGINS := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

.PHONY: app run test render clean

app:
	swift build -c release --product VigieC
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp .build/release/VigieC $(APP)/Contents/MacOS/Vigie-C
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace VigieRepo -string "$(REPO)" $(APP)/Contents/Info.plist
	codesign --force -s - $(APP)
	codesign --verify $(APP)

run: app
	open $(APP)

test:
	swift test -Xswiftc -plugin-path -Xswiftc $(TESTING_PLUGINS)

# needs a demo server: PORT=4793 node ../../core/server.mjs --demo
render: app
	VIGIE_PORT=4793 $(APP)/Contents/MacOS/Vigie-C --render shots

clean:
	rm -rf .build build
