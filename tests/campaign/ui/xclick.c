// Minimal XTest clicker for offscreen (Xvfb) UI checks: xclick X Y [BUTTON] (button 0 = move only)
#include <X11/Xlib.h>
#include <X11/extensions/XTest.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char **argv)
{
	if (argc < 3) return 2;
	Display *d = XOpenDisplay(NULL);
	if (!d) return 1;
	XTestFakeMotionEvent(d, -1, atoi(argv[1]), atoi(argv[2]), CurrentTime);
	XFlush(d);
	usleep(100000);
	if (argc > 3 && atoi(argv[3]) == 0) /* move only */
	{
		XCloseDisplay(d);
		return 0;
	}
	XTestFakeButtonEvent(d, argc > 3 ? atoi(argv[3]) : 1, True, CurrentTime);
	XFlush(d);
	usleep(80000);
	XTestFakeButtonEvent(d, argc > 3 ? atoi(argv[3]) : 1, False, CurrentTime);
	XFlush(d);
	XCloseDisplay(d);
	return 0;
}
