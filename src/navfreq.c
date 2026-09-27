/*
 * aa_navfreq — restore the NAV1/NAV2 frequency window on the TorqueSim SR22 PFD.
 *
 * The TorqueSim sr_systems plugin draws a Cirrus-Perspective-style "% Power"
 * box over the top-left corner of the stock G1000 PFD, hiding the NAV
 * frequency window that Laminar's G1000 still renders underneath. This plugin
 * registers an "after" draw callback on the same device and paints the NAV
 * frequencies back on top.
 *
 * X-Plane runs "after" avionics draw callbacks newest-registration-first, so
 * the earliest registration draws last and ends up on top. The plugin folder
 * is named aa_navfreq so it enables (and registers) before sr_systems.
 *
 * Text is rendered from a glyph atlas rasterized at build time from the
 * TorqueSim g1000.ttf (see tools/gen_font.py), so it matches the display font.
 */

#include <stdio.h>
#include <string.h>

#if IBM
#include <windows.h>
#include <GL/gl.h>
#elif LIN
#include <GL/gl.h>
#else
#include <OpenGL/gl.h>
#endif

#include "XPLMDisplay.h"
#include "XPLMDataAccess.h"
#include "XPLMGraphics.h"
#include "XPLMUtilities.h"

#include "g1000_font.h"

/* ------------------------------------------------------------------ */
/* Layout — device screen is 1024x768; the TorqueSim power box covers  */
/* roughly x 0..263, y 716..768 (GL coords, origin bottom-left).       */
/* Rows are given as the TOP edge of the text line.                    */

#define BOX_X0        0
#define BOX_X1      265       /* 3-char VOR ident ends at 232 + 3*11 = 265 */
#define BOX_Y0      716
#define BOX_Y1      768

/* Column order matches the Laminar X1000 MFD bar (verified against live
 * datarefs): label, standby, swap arrow, active, station ident.          */
#define ROW1_TOP    765       /* NAV1 */
#define ROW2_TOP    740       /* NAV2 */
#define COL_LABEL     6
#define COL_STANDBY  64
#define COL_ACTIVE  164
#define COL_IDENT   232

static float COL_GREEN[3] = { 0.20f, 1.00f, 0.20f };
static float COL_WHITE[3] = { 0.95f, 0.95f, 0.95f };
static float COL_AMBER[3] = { 1.00f, 0.85f, 0.35f };

/* ------------------------------------------------------------------ */

static XPLMDataRef drNav1Act, drNav1Stb, drNav2Act, drNav2Stb;
static XPLMDataRef drNav1Id, drNav2Id;
static XPLMDataRef drPfdState;          /* afm/sr/avionics/g1000PFD, may be NULL */
static int         triedPfdState = 0;
static XPLMAvionicsID gAvionics = NULL;
static GLuint      gFontTex = 0;

static void ensure_font_tex(void)
{
    if (gFontTex)
        return;
    glGenTextures(1, &gFontTex);
    glBindTexture(GL_TEXTURE_2D, gFontTex);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 1);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_ALPHA, FONT_ATLAS_W, FONT_ATLAS_H, 0,
                 GL_ALPHA, GL_UNSIGNED_BYTE, FONT_ATLAS);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
}

static const glyph_t *find_glyph(int cp)
{
    for (int i = 0; i < FONT_NGLYPHS; i++)
        if (FONT_GLYPHS[i].cp == cp)
            return &FONT_GLYPHS[i];
    return NULL;
}

/* Draw text with (x, yTop) = top-left pen position in device coords. */
static void draw_text(float x, float yTop, const float rgb[3], const char *s)
{
    XPLMSetGraphicsState(0, 1, 0, 0, 1, 0, 0);
    glBindTexture(GL_TEXTURE_2D, gFontTex);
    glColor4f(rgb[0], rgb[1], rgb[2], 1.0f);
    glBegin(GL_QUADS);
    for (; *s; s++) {
        const glyph_t *g = find_glyph((unsigned char)*s);
        if (!g)
            continue;
        float x0 = x + g->dx;
        float y1 = yTop - g->dy;
        float y0 = y1 - g->h;
        float u0 = (float)g->x / FONT_ATLAS_W;
        float u1 = (float)(g->x + g->w) / FONT_ATLAS_W;
        float v0 = 0.0f;
        float v1 = (float)g->h / FONT_ATLAS_H;
        glTexCoord2f(u0, v1); glVertex2f(x0,        y0);
        glTexCoord2f(u1, v1); glVertex2f(x0 + g->w, y0);
        glTexCoord2f(u1, v0); glVertex2f(x0 + g->w, y1);
        glTexCoord2f(u0, v0); glVertex2f(x0,        y1);
        x += g->adv;
    }
    glEnd();
}

static void fmt_freq(char *buf, size_t n, int hz10)
{
    /* dataref unit: e.g. 11010 -> "110.10" */
    snprintf(buf, n, "%d.%02d", hz10 / 100, hz10 % 100);
}

/* Double-headed swap arrow centered at (cx, cy); g1000.ttf has no arrow
 * glyphs, so build it from a bar and two triangle heads. */
static void draw_arrow(float cx, float cy, const float rgb[3])
{
    const float half = 10.0f, head = 5.0f, bar = 1.2f;

    XPLMSetGraphicsState(0, 0, 0, 0, 1, 0, 0);
    glColor4f(rgb[0], rgb[1], rgb[2], 1.0f);
    glBegin(GL_QUADS);
    glVertex2f(cx - half + head, cy - bar);
    glVertex2f(cx + half - head, cy - bar);
    glVertex2f(cx + half - head, cy + bar);
    glVertex2f(cx - half + head, cy + bar);
    glEnd();
    glBegin(GL_TRIANGLES);
    glVertex2f(cx - half, cy);                     /* left head  */
    glVertex2f(cx - half + head, cy + head);
    glVertex2f(cx - half + head, cy - head);
    glVertex2f(cx + half, cy);                     /* right head */
    glVertex2f(cx + half - head, cy + head);
    glVertex2f(cx + half - head, cy - head);
    glEnd();
}

static void draw_row(float yTop, const char *label, int act, int stb, XPLMDataRef drId)
{
    char bufA[16], bufS[16], ident[8] = "";
    fmt_freq(bufA, sizeof(bufA), act);
    fmt_freq(bufS, sizeof(bufS), stb);
    if (drId) {
        int n = XPLMGetDatab(drId, ident, 0, sizeof(ident) - 1);
        ident[n > 0 ? n : 0] = '\0';
    }

    draw_text(COL_LABEL,   yTop, COL_WHITE, label);
    draw_text(COL_STANDBY, yTop, COL_WHITE, bufS);
    draw_text(COL_ACTIVE,  yTop, COL_GREEN, bufA);
    draw_text(COL_IDENT,   yTop, COL_AMBER, ident);
    draw_arrow((COL_STANDBY + 63 + COL_ACTIVE) / 2.0f, yTop - 8.0f, COL_WHITE);
}

static int draw_cb(XPLMDeviceID id, int isBefore, void *refcon)
{
    (void)id; (void)refcon;
    if (isBefore)
        return 1;

    /* Skip while the TorqueSim G1000 state machine says the PFD is not in
     * normal operation (0=off .. 3=running), so we don't paint over the
     * boot/AHRS-align screens. Dataref lives in sr_systems; resolve late. */
    if (!triedPfdState) {
        drPfdState = XPLMFindDataRef("afm/sr/avionics/g1000PFD");
        triedPfdState = 1;
    }
    if (drPfdState && XPLMGetDatai(drPfdState) < 3)
        return 1;

    ensure_font_tex();

    /* Laminar's native X1000 renderer leaves back-face culling enabled (with
     * a flipped front face), which silently drops our counter-clockwise
     * quads. Culling isn't XPLMSetGraphicsState-managed, so switch it off
     * directly and put it back afterwards. */
    GLboolean wasCulling = glIsEnabled(GL_CULL_FACE);
    glDisable(GL_CULL_FACE);

    XPLMSetGraphicsState(0 /*fog*/, 0 /*tex units*/, 0 /*lighting*/,
                         0 /*alpha test*/, 1 /*alpha blend*/,
                         0 /*depth test*/, 0 /*depth write*/);

    glColor4f(0.0f, 0.0f, 0.0f, 1.0f);
    glBegin(GL_QUADS);
    glVertex2i(BOX_X0, BOX_Y0);
    glVertex2i(BOX_X1, BOX_Y0);
    glVertex2i(BOX_X1, BOX_Y1);
    glVertex2i(BOX_X0, BOX_Y1);
    glEnd();

    draw_row(ROW1_TOP, "NAV1", XPLMGetDatai(drNav1Act), XPLMGetDatai(drNav1Stb), drNav1Id);
    draw_row(ROW2_TOP, "NAV2", XPLMGetDatai(drNav2Act), XPLMGetDatai(drNav2Stb), drNav2Id);

    if (wasCulling)
        glEnable(GL_CULL_FACE);

    return 1;
}

/* X-Plane runs "after" draw callbacks newest-registration-first, so the
 * EARLIEST registration draws last and ends up on top (verified empirically
 * against sr_systems). Hence: register immediately at enable, and the plugin
 * folder is named aa_navfreq so it enables before sr_systems. */
static void do_register(void)
{
    XPLMCustomizeAvionics_t av;
    memset(&av, 0, sizeof(av));
    av.structSize        = sizeof(av);
    av.deviceId          = xplm_device_G1000_PFD_1;
    av.drawCallbackAfter = draw_cb;

    gAvionics = XPLMRegisterAvionicsCallbacksEx(&av);
    XPLMDebugString(gAvionics
        ? "aa_navfreq: avionics draw callback registered on G1000 PFD 1\n"
        : "aa_navfreq: ERROR - failed to register avionics callbacks\n");
}

/* ------------------------------------------------------------------ */

PLUGIN_API int XPluginStart(char *outName, char *outSig, char *outDesc)
{
    strcpy(outName, "SR22 NAV Frequency Restore");
    strcpy(outSig,  "spamies.sr22.navfreq");
    strcpy(outDesc, "Draws NAV1/NAV2 frequencies over the TorqueSim %Power box on the PFD.");

    drNav1Act = XPLMFindDataRef("sim/cockpit2/radios/actuators/nav1_frequency_hz");
    drNav1Stb = XPLMFindDataRef("sim/cockpit2/radios/actuators/nav1_standby_frequency_hz");
    drNav2Act = XPLMFindDataRef("sim/cockpit2/radios/actuators/nav2_frequency_hz");
    drNav2Stb = XPLMFindDataRef("sim/cockpit2/radios/actuators/nav2_standby_frequency_hz");
    drNav1Id  = XPLMFindDataRef("sim/cockpit2/radios/indicators/nav1_nav_id");
    drNav2Id  = XPLMFindDataRef("sim/cockpit2/radios/indicators/nav2_nav_id");

    return drNav1Act && drNav1Stb && drNav2Act && drNav2Stb;
}

PLUGIN_API void XPluginStop(void) { }

PLUGIN_API int XPluginEnable(void)
{
    do_register();
    return 1;
}

PLUGIN_API void XPluginDisable(void)
{
    if (gAvionics) {
        XPLMUnregisterAvionicsCallbacks(gAvionics);
        gAvionics = NULL;
    }
}

PLUGIN_API void XPluginReceiveMessage(XPLMPluginID from, int msg, void *param)
{
    (void)from; (void)msg; (void)param;
}
