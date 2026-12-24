#include "../windows/runner/window_bounds.h"
#include <cassert>
#include <iostream>
using window_bounds::Rect;
void inside(Rect r, Rect work) { assert(r.width > 0 && r.height > 0);assert(r.x >= work.x && r.y >= work.y);assert(r.x+r.width <= work.x+work.width);assert(r.y+r.height <= work.y+work.height); }
int main() {
  for (Rect work : {Rect{0,0,1920,1040},Rect{0,0,1366,728},Rect{-1920,40,1920,1040},Rect{40,0,1280,720},Rect{0,0,800,560}}) {
    for (unsigned dpi : {96u,120u,144u,192u,240u}) {
      auto r=window_bounds::Default(work,dpi,1100,720);inside(r,work);
      inside(window_bounds::Restore({-8000,5000,2000,1500},work,96,dpi),work);
    }
  }
  Rect work{0,0,1920,1040}; auto saved=window_bounds::Restore({220,150,1000,700},work,96,96);
  assert(saved.x==220 && saved.y==150 && saved.width==1000 && saved.height==700);
  auto dpi=window_bounds::Restore({100,100,800,500},{0,0,3000,2000},96,144);
  assert(dpi.width==1200 && dpi.height==750);
  std::cout << "Window bounds: DPI, taskbars, smaller screens, negative monitor origins, disconnected monitors and restored sizes pass.\n";
}
