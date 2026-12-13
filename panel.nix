# For plasma-manager users. Add Orbit without recreating any existing panels.
{
  imports = [ ./default.nix ];

  programs.plasma.startup.startupScript.orbit = {
    priority = 4;
    text = ''
      qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
        panels().forEach(function (panel) {
          const widgets = panel.widgets();
          if (widgets.some(w => w.type === "dev.sandyman.aiusage")) return;
          if (!widgets.some(w => w.type === "org.kde.plasma.icontasks" ||
                               w.type === "org.kde.plasma.taskmanager")) return;
          const before = widgets.find(w => w.type === "org.kde.plasma.kimpanel") ||
                         widgets.find(w => w.type === "org.kde.plasma.systemtray");
          const orbit = panel.addWidget("dev.sandyman.aiusage");
          if (before && orbit) orbit.index = before.index;
        });
      '
    '';
  };
}
