CXXFLAGS += -std=c++17 -O3 -fPIC -Wall -Wextra -ffp-contract=fast
QT = $(shell pkg-config --cflags --libs Qt5Widgets Qt5Concurrent Qt5DBus libpulse-simple)
arcveil: main.cpp audio.h dsp.h kernels.h ui.h controls.h
	$(CXX) $(CXXFLAGS) main.cpp -o $@ $(QT)
kernels.h: ../Sources/EarData.swift kernels.py
	python3 kernels.py > $@.tmp && mv $@.tmp $@
route-test: tests/route.cpp audio.h dsp.h kernels.h
	$(CXX) $(CXXFLAGS) $< -o $@ $(QT)
utility-test: tests/utility.cpp main.cpp audio.h dsp.h kernels.h ui.h controls.h
	$(CXX) $(CXXFLAGS) $< -o $@ $(QT)
test: route-test utility-test
	$(CXX) $(CXXFLAGS) -I. tests/dsp.cpp -o dsp-test
	./dsp-test
