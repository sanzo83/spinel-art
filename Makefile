SPINEL ?= $(shell command -v spinel 2>/dev/null || echo ../spinel/bin/spinel)
TARGET  = spinel-art
SRC     = spinel_art.rb

.PHONY: all build bench clean

all: $(TARGET)

build: $(TARGET)

$(TARGET): $(SRC)
	@if [ ! -x "$(SPINEL)" ]; then \
		echo "Error: spinel compiler not found (tried '$(SPINEL)')." >&2; \
		echo "Install spinel on PATH or run: make SPINEL=/path/to/spinel" >&2; \
		exit 1; \
	fi
	$(SPINEL) $(SRC) -o $(TARGET)

bench: $(TARGET)
	SPINEL_BIN="$(SPINEL)" ./compare.sh

clean:
	rm -f $(TARGET) spinel_art.c
