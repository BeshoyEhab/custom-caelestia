#pragma once

#include "configobject.hpp"

#include <qvariant.h>

namespace caelestia::config {

// Placement data for the widget surfaces: one list of surfaces, shared by every
// screen (a surface picks its screen by name). Empty means "no layout written
// yet", which is how the QML side knows to derive one from Config.bar.entries.
class LayoutConfig : public ConfigObject {
    Q_OBJECT
    QML_ANONYMOUS

    CONFIG_GLOBAL_PROPERTY(QVariantList, surfaces, {})

public:
    explicit LayoutConfig(QObject* parent = nullptr)
        : ConfigObject(parent) {}
};

} // namespace caelestia::config
