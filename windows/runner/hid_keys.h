#pragma once
#include <cstdint>
#include <optional>
#include <string>
struct HidKey { int usage; int modifier = 0; };
inline std::optional<HidKey> HidFromChar(unsigned char c) {
  if (c >= 'a' && c <= 'z') return HidKey{c - 'a' + 4};
  if (c >= 'A' && c <= 'Z') return HidKey{c - 'A' + 4, 2};
  if (c >= '1' && c <= '9') return HidKey{c - '1' + 30};
  if (c == '0') return HidKey{39};
  if (c == '\n' || c == '\r') return HidKey{40};
  if (c == '\t') return HidKey{43};
  if (c == ' ') return HidKey{44};
  const std::string plain = "-=[]\\;'`,./", shifted = "_+{}|:\"~<>?", digits = "!@#$%^&*()";
  const int usages[] = {45,46,47,48,49,51,52,53,54,55,56};
  auto i = plain.find(c); if (i != std::string::npos) return HidKey{usages[i]};
  i = shifted.find(c); if (i != std::string::npos) return HidKey{usages[i], 2};
  i = digits.find(c); if (i != std::string::npos) return HidKey{i == 9 ? 39 : 30 + static_cast<int>(i), 2};
  return std::nullopt;
}
