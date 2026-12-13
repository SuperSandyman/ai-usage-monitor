{ pkgs, ... }:
let
  collector = pkgs.writeShellApplication {
    name = "ai-usage";
    text = ''
      exec ${pkgs.python3}/bin/python3 -I ${./usage.py} "$@"
    '';
  };
  widget = pkgs.runCommand "plasma-ai-usage" { } ''
    cp -r ${./plasmoid} "$out"
    chmod -R u+w "$out"
    substituteInPlace "$out/contents/ui/main.qml" \
      --replace-fail '@collector@' '${pkgs.lib.getExe collector}'
  '';
in
{
  home.file.".local/bin/ai-usage".source = pkgs.lib.getExe collector;
  xdg.dataFile."plasma/plasmoids/dev.sandyman.aiusage".source = widget;
}
