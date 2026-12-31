cmake_minimum_required(VERSION 3.28)

project(kourier)

find_package(ECM 6.0 REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
include(KDEInstallDirs)
include(ECMUninstallTarget)

include(ECMFindQmlModule)
ecm_find_qmlmodule(org.kde.kirigami REQUIRED)
find_package(KF6 REQUIRED COMPONENTS QQC2DesktopStyle)
find_package(Qt6 REQUIRED COMPONENTS WaylandClient)
find_package(WaylandScanner REQUIRED)

add_custom_target(kourier
    ALL
    COMMAND cargo build --release --locked --target-dir ${CMAKE_CURRENT_BINARY_DIR}
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    BYPRODUCTS ${CMAKE_BINARY_DIR}/release
)

install(
    PROGRAMS
        ${CMAKE_CURRENT_BINARY_DIR}/release/kourier
        ${CMAKE_CURRENT_BINARY_DIR}/release/kourier-signin
    DESTINATION ${KDE_INSTALL_BINDIR}
)

install(
    FILES org.kourier.desktop
    DESTINATION ${KDE_INSTALL_APPDIR}
)

install(
    FILES src/svg/kourier.svg
    DESTINATION ${KDE_INSTALL_ICONDIR}/hicolor/scalable/apps
    RENAME kourier.svg
)

install(
    FILES vendor/unicode-license.txt
    DESTINATION ${KDE_INSTALL_DATAROOTDIR}/licenses/kourier
)
