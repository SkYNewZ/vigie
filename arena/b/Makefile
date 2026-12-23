APP := build/Vigie-B.app
REPO := $(abspath ../..)

.PHONY: app run check shots clean

app:
	swift build -c release --product VigieB
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp .build/release/VigieB $(APP)/Contents/MacOS/Vigie-B
	cp Support/Info.plist $(APP)/Contents/
	plutil -replace VigieRepo -string "$(REPO)" $(APP)/Contents/Info.plist
	codesign --force -s - $(APP)
	codesign --verify $(APP)

run: app
	open $(APP)

check: app
	$(APP)/Contents/MacOS/Vigie-B --check

shots: app
	$(APP)/Contents/MacOS/Vigie-B --render shots

clean:
	rm -rf .build build
