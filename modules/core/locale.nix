# Time zone and language. A host elsewhere sets its own `time.timeZone`.
{ lib, ... }:
{
  time.timeZone = lib.mkDefault "America/Denver";
  i18n.defaultLocale = "en_US.UTF-8";
}
