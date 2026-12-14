window.DOCUMENTATION_ITEMS = window.DOCUMENTATION_ITEMS || {};

/** @type {Object} */
const pocketLockProtectionDefinition = {
  item_title: "Pocket Lock Protection",
  icon_name: "lock",
  header_container: {
    title: "Full-Screen Immersive Pocket Lock Overlay",
    description: "Root-level immersiveSticky touch barrier covering AppBar, status bar, display cutout, and navigation buttons with a randomized 4-digit PIN challenge while keeping live metrics visible underneath.",
    badge_list: [
      { icon_name: "pin", badge_label: "Dynamic 4-Digit Challenge" },
      { icon_name: "fullscreen", badge_label: "immersiveSticky Full-Screen" },
      { icon_name: "visibility", badge_label: "100% Background Visibility" }
    ],
    banner_image: {
      image_path: "assets/lock_overlay.png",
      shrink: true
    }
  },
  tab_list: [
    {
      tab_title: "Lock Mechanism",
      icon_name: "security",
      section_blocks: [
        {
          block_type: "paragraph",
          heading_title: "Preventing Accidental Pocket Touches",
          paragraph_text: "When riding with your phone stowed inside a jacket pocket or tank bag, stray fabric touches can pull down the notification panel, press home/navigation buttons, disconnect Bluetooth, or clear logs. Activating the Pocket Lock mounts LockOverlay in a root-level Stack above the entire Scaffold and engages SystemUiMode.immersiveSticky with edge-to-edge display cutout rendering—hiding system bars and absorbing all touch input while leaving live telemetry readouts legible underneath. Unlocking cleanly restores SystemUiMode.edgeToEdge."
        },
        {
          block_type: "table",
          heading_title: "Keypad & Verification Security",
          table_headers: ["Property", "Specification", "Behavior"],
          table_rows: [
            ["PIN Generation", "Random 4 Digits", "Regenerated on every lock activation and displayed clearly in quotes"],
            ["Keypad Layout", "3x4 Circular Pad", "Large glove-friendly numeric buttons plus CLR and Backspace controls"],
            ["Mismatch Feedback", "Horizontal Shake & Flash", "Keypad shakes with danger-red border glow and clears input automatically"],
            ["System Bars & Cutout", "immersiveSticky + Edge-to-Edge", "Hides notification shade & home/nav buttons while covering full viewport (0,0)-(W,H); restores edgeToEdge on unlock"],
            ["Telemetry Continuity", "Non-Blocking Root Stack", "BLE acquisition, VE math, and disk file streaming run uninterrupted underneath"]
          ]
        }
      ]
    }
  ],
  hide_tabs: false,
  hide_toc: false
};

window.DOCUMENTATION_ITEMS["data/navigation-items/pocket-lock-protection.js"] = pocketLockProtectionDefinition;
