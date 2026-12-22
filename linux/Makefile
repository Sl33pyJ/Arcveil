CXXFLAGS += -std=c++17 -O3 -fPIC -Wall -Wextra -ffp-contract=fast
QT = $(shell pkg-config --cflags --libs Qt5Widgets Qt5Concurrent libpulse-simple)
arcveil: main.cpp audio.h dsp.h kernels.h ui.h
	$(CXX) $(CXXFLAGS) main.cpp -o $@ $(QT)
kernels.h: ../Sources/EarData.swift kernels.py
	python3 kernels.py > $@.tmp && mv $@.tmp $@
route-test: tests/route.cpp audio.h dsp.h kernels.h
	$(CXX) $(CXXFLAGS) $< -o $@ $(QT)
test: route-test
	$(CXX) $(CXXFLAGS) -I. tests/dsp.cpp -o dsp-test
	./dsp-test
