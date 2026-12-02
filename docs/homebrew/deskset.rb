cask "deskset" do
  version "1.0.0"
  sha256 "REPLACE_WITH_SHA256_OF_DMG"

  url "https://github.com/OWNER/deskset/releases/download/v#{version}/Deskset-#{version}.dmg"
  name "Deskset"
  desc "Save and restore window layouts across displays and desktops"
  homepage "https://github.com/OWNER/deskset"

  depends_on macos: ">= :ventura"

  app "Deskset.app"

  zap trash: [
    "~/Library/Application Support/Deskset",
    "~/Library/Preferences/io.github.deskset.plist",
  ]
end
