# Builds Quickshell with only what the menu uses and bundles it with the Qt files it loads. Run through build.sh.
# Ubuntu 24.04 is the oldest system with COSMIC: what is built here runs there and on everything newer.
FROM ubuntu:24.04 AS build
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl xz-utils build-essential cmake ninja-build pkg-config python3-venv patchelf meson \
      libcli11-dev libjemalloc-dev libwayland-dev wayland-protocols libdrm-dev libgbm-dev libegl-dev libgl-dev libopengl-dev \
      libxkbcommon-dev libvulkan-dev spirv-tools libglib2.0-0t64 libfontconfig1 libdbus-1-3 libfreetype6 libxkbcommon-x11-0

# Qt's own build, fetched and checked by aqtinstall
ARG QT AQT
RUN python3 -m venv /opt/aqt && /opt/aqt/bin/pip install --no-cache-dir "aqtinstall==$AQT"
RUN /opt/aqt/bin/aqt install-qt linux desktop "$QT" linux_gcc_64 --outputdir /opt/qt -m qtshadertools

# Qt 6.12 is written against newer Wayland headers than Ubuntu 24.04 has; only the build uses this copy
ARG WAYLAND WAYLAND_SHA256
RUN apt-get install -y --no-install-recommends libffi-dev libexpat1-dev \
 && curl -sfL "https://gitlab.freedesktop.org/wayland/wayland/-/releases/$WAYLAND/downloads/wayland-$WAYLAND.tar.xz" -o /tmp/wl.txz \
 && echo "$WAYLAND_SHA256  /tmp/wl.txz" | sha256sum -c - \
 && mkdir /tmp/wl && tar -xJf /tmp/wl.txz -C /tmp/wl --strip-components=1 \
 && meson setup /tmp/wl/build /tmp/wl --prefix=/usr --libdir=lib/x86_64-linux-gnu -Dtests=false -Ddocumentation=false -Ddtd_validation=false \
 && ninja -C /tmp/wl/build install

ARG WAYLAND_PROTOCOLS WAYLAND_PROTOCOLS_SHA256
RUN curl -sfL "https://gitlab.freedesktop.org/wayland/wayland-protocols/-/releases/$WAYLAND_PROTOCOLS/downloads/wayland-protocols-$WAYLAND_PROTOCOLS.tar.xz" -o /tmp/wp.txz \
 && echo "$WAYLAND_PROTOCOLS_SHA256  /tmp/wp.txz" | sha256sum -c - \
 && mkdir /tmp/wp && tar -xJf /tmp/wp.txz -C /tmp/wp --strip-components=1 \
 && meson setup /tmp/wp/build /tmp/wp --prefix=/usr -Dtests=false && ninja -C /tmp/wp/build install

ARG QUICKSHELL QUICKSHELL_SHA256
RUN curl -sfL "https://github.com/quickshell-mirror/quickshell/archive/refs/tags/v$QUICKSHELL.tar.gz" -o /tmp/qs.tgz \
 && echo "$QUICKSHELL_SHA256  /tmp/qs.tgz" | sha256sum -c - \
 && mkdir /src && tar -xzf /tmp/qs.tgz -C /src --strip-components=1
RUN cmake -S /src -B /src/build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="/opt/qt/$QT/gcc_64" -DCMAKE_INSTALL_PREFIX=/opt/quickshell \
      -DDISTRIBUTOR="nier-cosmic bundle" -DGIT_REVISION="tag-v$QUICKSHELL" -DINSTALL_QML_PREFIX=qml -DCRASH_HANDLER=OFF \
      -DWAYLAND_SESSION_LOCK=OFF -DWAYLAND_TOPLEVEL_MANAGEMENT=OFF -DHYPRLAND=OFF -DSCREENCOPY=OFF -DX11=OFF -DI3=OFF \
      -DSERVICE_STATUS_NOTIFIER=OFF -DSERVICE_PIPEWIRE=OFF -DSERVICE_MPRIS=OFF -DSERVICE_PAM=OFF -DSERVICE_POLKIT=OFF \
      -DSERVICE_GREETD=OFF -DSERVICE_UPOWER=OFF -DSERVICE_NOTIFICATIONS=OFF -DBLUETOOTH=OFF -DNETWORK=OFF \
 && ninja -C /src/build && ninja -C /src/build install

COPY bundle.sh versions /tmp/
RUN bash /tmp/bundle.sh "/opt/qt/$QT/gcc_64" /opt/quickshell /src /bundle

FROM scratch
COPY --from=build /bundle/out/ /
