# Next-version reminder

User explicitly requested remembering these for the next version:

- Work on a new controller design.
- Review how the current mappings page works, then discuss/redesign its mapping experience.

Do not interpret this as deferring the current keyboard changes or the Controller → Profile → Layout hierarchy. Those are current-version work, with mappings owned by a profile and layouts owning placement/appearance.

Current mapping semantics: Controller output = Gamepad uses generic gamepad reports with PC keys mapped to actions. Controller output = Keyboard mappings uses touch-to-key assignments while physical PC keys forward directly. Keyboard output and PC input columns edit different sides of that conversion. Save applies the profile’s choice.

Mouse/trackpad and adjustable cursor-stick input were assessed only, not approved for implementation. Windows sender hardware testing remains outstanding. The phone-as-controller/PC-as-receiver Android “could not connect” popup is a separate reported issue; guards/diagnostics are added, but disappearance must be verified by the user.
