window.DOCUMENTATION_ITEMS = window.DOCUMENTATION_ITEMS || {};

/** @type {Object} */
const apiReferenceDefinition = {
  item_title: "API Reference",
  icon_name: "code",
  header_container: {
    title: "Comprehensive API & Service Reference",
    description: "Exhaustive class responsibilities, UI widgets, layout services, and telemetry contracts across ECU Logger.",
    badge_list: [
      { icon_name: "developer_board", badge_label: "Dart & Flutter SDK" },
      { icon_name: "integration_instructions", badge_label: "Public Services & Widgets" }
    ],
    banner_image: {
      image_path: "assets/font_dialog.png",
      shrink: true
    }
  },
  tab_list: [
    {
      tab_title: "Services & UI Widgets",
      icon_name: "menu_book",
      section_blocks: [
        {
          block_type: "table",
          heading_title: "Core Services & Models",
          table_headers: ["Class", "Type", "Responsibilities"],
          table_rows: [
            ["BleService", "Singleton", "BLE peripheral scanning, OBD adapter prioritization, Rx/Tx GATT streams, and connection management."],
            ["Elm327Protocol", "Static Utility", "AT command sequences, response sanitization, Mode 01 PID parsing, and Yamaha CAN frame decoding."],
            ["TelemetryEngine", "ChangeNotifier", "Live metric state snapshot, Speed-Density VE math, VVA hysteresis, and 200-line rolling log buffer."],
            ["DashboardLayoutService", "ChangeNotifier", "Persists deduplicated Cockpit Designs (JSON), protects Factory Cockpit, manages Edit drafts, and drives Frozen Previews."],
            ["FileLoggerService", "Singleton", "Buffered asynchronous writes for raw CAN logs, CSV telemetry rows, 16x11 JSON remap matrices, custom folder persistence, and Android SAF URI normalization."],
            ["OnboardingService", "Singleton", "Tracks first-launch onboarding completion state for the motorcycle metadata research walkthrough."]
          ]
        },
        {
          block_type: "table",
          heading_title: "Cockpit UI Components",
          table_headers: ["Widget", "Role", "Key Capabilities"],
          table_rows: [
            ["DashboardFlowLayout", "StatefulWidget", "Adaptive 4/6/8-column 2D grid packer, AnimatedPositioned slide reflow, drag-only jiggle, 8-point pixel resize overlay."],
            ["MetricCard", "StatelessWidget", "View Mode flush telemetry card & Edit Mode bordered card with overflow-safe typography up to 80.0 pt."],
            ["SavedLayoutsDialog", "StatefulWidget", "Simplified grid-only miniature card carousel with side-by-side Preview and Delete controls inside a glassmorphic backdrop."],
            ["FontSizeDialog (Card Settings)", "StatefulWidget", "Per-card customization dialog supporting up to 80.0 pt sliders plus Left/Center/Right text alignment for Title, Value, and Unit."],
            ["LogFolderDialog", "StatefulWidget", "Glassmorphic storage folder picker with system browse, direct path edit, quick presets, and auto-shown Grant All Files Access recovery."],
            ["GlassDialog", "Utility", "Shared glassmorphism frosted blur backdrop wrapper used across all modal dialogs."],
            ["LockOverlay", "StatefulWidget", "Root-level immersiveSticky full-screen pocket lock with randomized 4-digit PIN keypad and edge-to-edge restoration."],
            ["OnboardingScreen & AboutScreen", "Widgets", "First-time unDraw SVG onboarding carousel and rider-friendly About page accessible from the title bar info (i) icon."],
            ["LogDrawer", "StatefulWidget", "Collapsible bottom monospace console drawer rendered in Google Sans Code."]
          ]
        }
      ]
    }
  ],
  hide_tabs: false,
  hide_toc: false
};

window.DOCUMENTATION_ITEMS["data/navigation-items/api-reference.js"] = apiReferenceDefinition;
