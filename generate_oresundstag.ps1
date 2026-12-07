$ErrorActionPreference = "Stop"

$outDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$glbPath = Join-Path $outDir "oresundstag_4513.glb"

$csharpCode = @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Text;

public class OresundstagBuilder
{
    public struct Vec3
    {
        public float X, Y, Z;
        public Vec3(float x, float y, float z) { X = x; Y = y; Z = z; }
        public static Vec3 operator +(Vec3 a, Vec3 b) { return new Vec3(a.X + b.X, a.Y + b.Y, a.Z + b.Z); }
        public static Vec3 operator -(Vec3 a, Vec3 b) { return new Vec3(a.X - b.X, a.Y - b.Y, a.Z - b.Z); }
        public static Vec3 operator *(Vec3 a, float s) { return new Vec3(a.X * s, a.Y * s, a.Z * s); }
        public static Vec3 Cross(Vec3 a, Vec3 b) { return new Vec3(
            a.Y * b.Z - a.Z * b.Y,
            a.Z * b.X - a.X * b.Z,
            a.X * b.Y - a.Y * b.X); }
        public float Len() { return (float)Math.Sqrt(X * X + Y * Y + Z * Z); }
        public Vec3 Norm()
        {
            float l = Len();
            return l > 1e-6f ? new Vec3(X / l, Y / l, Z / l) : new Vec3(0, 1, 0);
        }
    }

    public class MeshBucket
    {
        public string Name;
        public int MaterialIndex;
        public List<float> Pos = new List<float>();
        public List<float> Norm = new List<float>();
        public List<float> UV = new List<float>();
        public List<int> Indices = new List<int>();

        public MeshBucket(string name, int matIdx)
        {
            Name = name;
            MaterialIndex = matIdx;
        }

        public int AddVertex(Vec3 p, Vec3 n, float u, float v)
        {
            int idx = Pos.Count / 3;
            Pos.Add(p.X); Pos.Add(p.Y); Pos.Add(p.Z);
            Norm.Add(n.X); Norm.Add(n.Y); Norm.Add(n.Z);
            UV.Add(u); UV.Add(v);
            return idx;
        }

        public void AddTri(int a, int b, int c)
        {
            Indices.Add(a); Indices.Add(b); Indices.Add(c);
        }

        // CCW quad facing outward (v0, v1, v2, v3 in CCW order)
        public void AddQuad(Vec3 v0, Vec3 v1, Vec3 v2, Vec3 v3, float u0 = 0, float v0t = 0, float u1 = 1, float v1t = 1)
        {
            Vec3 n = Vec3.Cross(v1 - v0, v2 - v0).Norm();
            int i0 = AddVertex(v0, n, u0, v1t);
            int i1 = AddVertex(v1, n, u1, v1t);
            int i2 = AddVertex(v2, n, u1, v0t);
            int i3 = AddVertex(v3, n, u0, v0t);
            AddTri(i0, i1, i2);
            AddTri(i0, i2, i3);
        }

        public void AddBox(float cx, float cy, float cz, float sx, float sy, float sz)
        {
            float hx = sx * 0.5f, hy = sy * 0.5f, hz = sz * 0.5f;
            float x0 = cx - hx, x1 = cx + hx;
            float y0 = cy - hy, y1 = cy + hy;
            float z0 = cz - hz, z1 = cz + hz;

            // +Z front
            AddQuad(new Vec3(x0, y0, z1), new Vec3(x1, y0, z1), new Vec3(x1, y1, z1), new Vec3(x0, y1, z1));
            // -Z back
            AddQuad(new Vec3(x1, y0, z0), new Vec3(x0, y0, z0), new Vec3(x0, y1, z0), new Vec3(x1, y1, z0));
            // +X left
            AddQuad(new Vec3(x1, y0, z1), new Vec3(x1, y0, z0), new Vec3(x1, y1, z0), new Vec3(x1, y1, z1));
            // -X right
            AddQuad(new Vec3(x0, y0, z0), new Vec3(x0, y0, z1), new Vec3(x0, y1, z1), new Vec3(x0, y1, z0));
            // +Y top
            AddQuad(new Vec3(x0, y1, z1), new Vec3(x1, y1, z1), new Vec3(x1, y1, z0), new Vec3(x0, y1, z0));
            // -Y bottom
            AddQuad(new Vec3(x0, y0, z0), new Vec3(x1, y0, z0), new Vec3(x1, y0, z1), new Vec3(x0, y0, z1));
        }

        public void AddCylinderX(float x0, float x1, float cy, float cz, float r, int segs)
        {
            // Cylinder axis along X
            int baseIdx = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float ny = (float)Math.Cos(ang);
                float nz = (float)Math.Sin(ang);
                Vec3 n = new Vec3(0, ny, nz);
                AddVertex(new Vec3(x0, cy + r * ny, cz + r * nz), n, (float)i / segs, 0);
                AddVertex(new Vec3(x1, cy + r * ny, cz + r * nz), n, (float)i / segs, 1);
            }
            for (int i = 0; i < segs; i++)
            {
                int a = baseIdx + i * 2;
                int b = a + 1;
                int c = a + 2;
                int d = a + 3;
                // Outward winding for X-axis cylinder
                AddTri(a, c, b);
                AddTri(b, c, d);
            }
            // Caps
            int c0 = AddVertex(new Vec3(x0, cy, cz), new Vec3(-1, 0, 0), 0.5f, 0.5f);
            int c1 = AddVertex(new Vec3(x1, cy, cz), new Vec3(1, 0, 0), 0.5f, 0.5f);
            int ring0 = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float ny = (float)Math.Cos(ang);
                float nz = (float)Math.Sin(ang);
                AddVertex(new Vec3(x0, cy + r * ny, cz + r * nz), new Vec3(-1, 0, 0), 0.5f + 0.5f * ny, 0.5f + 0.5f * nz);
            }
            int ring1 = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float ny = (float)Math.Cos(ang);
                float nz = (float)Math.Sin(ang);
                AddVertex(new Vec3(x1, cy + r * ny, cz + r * nz), new Vec3(1, 0, 0), 0.5f + 0.5f * ny, 0.5f + 0.5f * nz);
            }
            for (int i = 0; i < segs; i++)
            {
                AddTri(c0, ring0 + i, ring0 + i + 1);
                AddTri(c1, ring1 + i + 1, ring1 + i);
            }
        }

        public void AddCylinderY(float cx, float y0, float y1, float cz, float r, int segs)
        {
            int baseIdx = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float nx = (float)Math.Cos(ang);
                float nz = (float)Math.Sin(ang);
                Vec3 n = new Vec3(nx, 0, nz);
                AddVertex(new Vec3(cx + r * nx, y0, cz + r * nz), n, (float)i / segs, 0);
                AddVertex(new Vec3(cx + r * nx, y1, cz + r * nz), n, (float)i / segs, 1);
            }
            for (int i = 0; i < segs; i++)
            {
                int a = baseIdx + i * 2;
                int b = a + 1;
                int c = a + 2;
                int d = a + 3;
                AddTri(a, b, c);
                AddTri(b, d, c);
            }
        }

        public void AddCylinderZ(float cx, float cy, float z0, float z1, float r, int segs)
        {
            int baseIdx = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float nx = (float)Math.Cos(ang);
                float ny = (float)Math.Sin(ang);
                Vec3 n = new Vec3(nx, ny, 0);
                AddVertex(new Vec3(cx + r * nx, cy + r * ny, z0), n, (float)i / segs, 0);
                AddVertex(new Vec3(cx + r * nx, cy + r * ny, z1), n, (float)i / segs, 1);
            }
            for (int i = 0; i < segs; i++)
            {
                int a = baseIdx + i * 2;
                int b = a + 1;
                int c = a + 2;
                int d = a + 3;
                AddTri(a, c, b);
                AddTri(b, c, d);
            }
            int c1 = AddVertex(new Vec3(cx, cy, z1), new Vec3(0, 0, 1), 0.5f, 0.5f);
            int ring1 = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                float nx = (float)Math.Cos(ang);
                float ny = (float)Math.Sin(ang);
                AddVertex(new Vec3(cx + r * nx, cy + r * ny, z1), new Vec3(0, 0, 1), 0.5f + 0.5f * nx, 0.5f + 0.5f * ny);
            }
            for (int i = 0; i < segs; i++)
            {
                AddTri(c1, ring1 + i, ring1 + i + 1);
            }
        }

        // Extrude a closed 2D profile (x, y) along Z from z0 to z1 (profile in CCW order looking from +Z)
        public void AddExtrudedProfileZ(List<Vec3> profileXY, float z0, float z1, bool capFront, bool capBack)
        {
            int n = profileXY.Count;
            // Side quads
            for (int i = 0; i < n; i++)
            {
                Vec3 p0 = profileXY[i];
                Vec3 p1 = profileXY[(i + 1) % n];
                Vec3 a = new Vec3(p0.X, p0.Y, z0);
                Vec3 b = new Vec3(p1.X, p1.Y, z0);
                Vec3 c = new Vec3(p1.X, p1.Y, z1);
                Vec3 d = new Vec3(p0.X, p0.Y, z1);
                // Outward normal for CCW profile in XY: edge (p1-p0) x (+Z) = (dy, -dx, 0)
                // Quad (a, b, c, d) has normal (b-a) x (c-a) = (p1-p0) x (+Z) -> outward!
                AddQuad(a, b, c, d);
            }
            // Centroid for caps
            float cx = 0, cy = 0;
            for (int i = 0; i < n; i++) { cx += profileXY[i].X; cy += profileXY[i].Y; }
            cx /= n; cy /= n;

            if (capFront)
            {
                int center = AddVertex(new Vec3(cx, cy, z1), new Vec3(0, 0, 1), 0.5f, 0.5f);
                int start = Pos.Count / 3;
                for (int i = 0; i < n; i++)
                    AddVertex(new Vec3(profileXY[i].X, profileXY[i].Y, z1), new Vec3(0, 0, 1), 0.5f, 0.5f);
                for (int i = 0; i < n; i++)
                    AddTri(center, start + i, start + (i + 1) % n);
            }
            if (capBack)
            {
                int center = AddVertex(new Vec3(cx, cy, z0), new Vec3(0, 0, -1), 0.5f, 0.5f);
                int start = Pos.Count / 3;
                for (int i = 0; i < n; i++)
                    AddVertex(new Vec3(profileXY[i].X, profileXY[i].Y, z0), new Vec3(0, 0, -1), 0.5f, 0.5f);
                for (int i = 0; i < n; i++)
                    AddTri(center, start + (i + 1) % n, start + i);
            }
        }

        // Tube swept along a closed 2D rounded-rect loop in XY plane at zCenter
        public void AddRubberDiaphragmRing(List<Vec3> loopXY, float zCenter, float tubeRadiusXY, float tubeDepthZ, int ringSegs)
        {
            int n = loopXY.Count;
            // Compute centroid
            float cx = 0, cy = 0;
            for (int i = 0; i < n; i++) { cx += loopXY[i].X; cy += loopXY[i].Y; }
            cx /= n; cy /= n;

            int baseIdx = Pos.Count / 3;
            for (int i = 0; i <= n; i++)
            {
                Vec3 p = loopXY[i % n];
                Vec3 pPrev = loopXY[(i - 1 + n) % n];
                Vec3 pNext = loopXY[(i + 1) % n];
                Vec3 tang = (pNext - pPrev).Norm();
                // Outward radial vector in XY (since loopXY is CCW)
                Vec3 outDir = new Vec3(tang.Y, -tang.X, 0).Norm();

                for (int j = 0; j <= ringSegs; j++)
                {
                    float phi = (float)(2.0 * Math.PI * j / ringSegs);
                    float c = (float)Math.Cos(phi);
                    float s = (float)Math.Sin(phi);
                    // Slightly flatter front face like real gummitryne
                    float rOut = tubeRadiusXY;
                    float rZ = tubeDepthZ;
                    Vec3 pos = new Vec3(
                        p.X + outDir.X * (c * rOut),
                        p.Y + outDir.Y * (c * rOut),
                        zCenter + s * rZ
                    );
                    Vec3 norm = new Vec3(outDir.X * c / rOut, outDir.Y * c / rOut, s / rZ).Norm();
                    AddVertex(pos, norm, (float)i / n, (float)j / ringSegs);
                }
            }
            int stride = ringSegs + 1;
            for (int i = 0; i < n; i++)
            {
                for (int j = 0; j < ringSegs; j++)
                {
                    int a = baseIdx + i * stride + j;
                    int b = baseIdx + (i + 1) * stride + j;
                    int c = baseIdx + (i + 1) * stride + (j + 1);
                    int d = baseIdx + i * stride + (j + 1);
                    // Verify outward CCW: i goes CCW around loop, j goes outDir -> +Z -> -outDir -> -Z
                    // (b - a) = tang, (d - a) = +Z at j=0 => tang x (+Z) = outDir! So (a, b, c) faces outward!
                    AddTri(a, b, c);
                    AddTri(a, c, d);
                }
            }
        }

        // Angled strut between two 3D points
        public void AddStrut(Vec3 a, Vec3 b, float radius)
        {
            Vec3 d = b - a;
            float len = d.Len();
            if (len < 1e-5f) return;
            Vec3 dir = d * (1f / len);
            Vec3 up = Math.Abs(dir.Y) < 0.9f ? new Vec3(0, 1, 0) : new Vec3(1, 0, 0);
            Vec3 right = Vec3.Cross(dir, up).Norm();
            Vec3 fwd = Vec3.Cross(right, dir).Norm();

            int segs = 8;
            int baseIdx = Pos.Count / 3;
            for (int i = 0; i <= segs; i++)
            {
                float ang = (float)(2.0 * Math.PI * i / segs);
                Vec3 radial = right * (float)Math.Cos(ang) + fwd * (float)Math.Sin(ang);
                AddVertex(a + radial * radius, radial, (float)i / segs, 0);
                AddVertex(b + radial * radius, radial, (float)i / segs, 1);
            }
            for (int i = 0; i < segs; i++)
            {
                int i0 = baseIdx + i * 2;
                int i1 = i0 + 1;
                int i2 = i0 + 2;
                int i3 = i0 + 3;
                AddTri(i0, i1, i2);
                AddTri(i1, i3, i2);
            }
        }
    }

    static List<Vec3> MakeRoundedRectProfile(float halfW, float yBot, float yTop, float rBot, float rTop, int cornerSegs)
    {
        // CCW profile in XY plane
        var pts = new List<Vec3>();
        // Bottom-right corner (-halfW + rBot, yBot + rBot), angles -PI/2 -> -PI? Wait:
        // Standard CCW starting at bottom-right (+halfW - rBot, yBot + rBot):
        // Corner 0: bottom-right (+halfW - rBot, yBot + rBot), angle -90 to 0
        for (int i = 0; i <= cornerSegs; i++)
        {
            float a = (float)(-Math.PI * 0.5 + (Math.PI * 0.5) * i / cornerSegs);
            pts.Add(new Vec3((halfW - rBot) + rBot * (float)Math.Cos(a), (yBot + rBot) + rBot * (float)Math.Sin(a), 0));
        }
        // Corner 1: top-right (+halfW - rTop, yTop - rTop), angle 0 to 90
        for (int i = 0; i <= cornerSegs; i++)
        {
            float a = (float)((Math.PI * 0.5) * i / cornerSegs);
            pts.Add(new Vec3((halfW - rTop) + rTop * (float)Math.Cos(a), (yTop - rTop) + rTop * (float)Math.Sin(a), 0));
        }
        // Corner 2: top-left (-halfW + rTop, yTop - rTop), angle 90 to 180
        for (int i = 0; i <= cornerSegs; i++)
        {
            float a = (float)(Math.PI * 0.5 + (Math.PI * 0.5) * i / cornerSegs);
            pts.Add(new Vec3((-halfW + rTop) + rTop * (float)Math.Cos(a), (yTop - rTop) + rTop * (float)Math.Sin(a), 0));
        }
        // Corner 3: bottom-left (-halfW + rBot, yBot + rBot), angle 180 to 270
        for (int i = 0; i <= cornerSegs; i++)
        {
            float a = (float)(Math.PI + (Math.PI * 0.5) * i / cornerSegs);
            pts.Add(new Vec3((-halfW + rBot) + rBot * (float)Math.Cos(a), (yBot + rBot) + rBot * (float)Math.Sin(a), 0));
        }
        return pts;
    }

    static byte[] GenerateCabNumberPng()
    {
        using (var bmp = new Bitmap(512, 160, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            g.Clear(Color.FromArgb(255, 28, 30, 34));
            using (var font = new Font("Arial", 84, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var brush = new SolidBrush(Color.FromArgb(245, 246, 248)))
            {
                var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
                g.DrawString("4513", font, brush, new RectangleF(0, 0, 512, 160), sf);
            }
            using (var ms = new MemoryStream())
            {
                bmp.Save(ms, ImageFormat.Png);
                return ms.ToArray();
            }
        }
    }

    static byte[] GenerateLiveryPng()
    {
        using (var bmp = new Bitmap(1024, 256, PixelFormat.Format32bppArgb))
        using (var g = Graphics.FromImage(bmp))
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
            g.Clear(Color.FromArgb(255, 202, 206, 212));
            using (var font = new Font("Arial", 92, FontStyle.Bold, GraphicsUnit.Pixel))
            using (var redBrush = new SolidBrush(Color.FromArgb(215, 38, 42)))
            {
                var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
                g.DrawString("øresundståg", font, redBrush, new RectangleF(0, 20, 1024, 216), sf);
            }
            using (var ms = new MemoryStream())
            {
                bmp.Save(ms, ImageFormat.Png);
                return ms.ToArray();
            }
        }
    }

    public static void Build(string outputPath)
    {
        // Materials:
        // 0: Silver Aluminum Body (#cacdd3, metallic 0.42, rough 0.34)
        // 1: Black Matte Rubber Nose (#18191c, metallic 0.02, rough 0.86)
        // 2: Dark Charcoal Cab/Door/Underbody (#23262b, metallic 0.15, rough 0.55)
        // 3: Tinted Window Glass (#121921, metallic 0.25, rough 0.08)
        // 4: Red Accent Stripe (#cc2228, metallic 0.12, rough 0.35)
        // 5: Steel Bogie & Wheels (#3d4147, metallic 0.78, rough 0.36)
        // 6: Bright Headlight Emissive (#fff8e6, emissive [1.0, 0.96, 0.86])
        // 7: Red Taillight Emissive (#ff1e1e, emissive [1.0, 0.08, 0.08])
        // 8: Cab Number 4513 Texture
        // 9: Side Livery oresundstag Texture
        // 10: Roof Grey Equipment (#8d9299, metallic 0.25, rough 0.55)

        var buckets = new MeshBucket[11];
        for (int i = 0; i < 11; i++) buckets[i] = new MeshBucket("Mat_" + i, i);

        var body = buckets[0];
        var rubber = buckets[1];
        var charcoal = buckets[2];
        var glass = buckets[3];
        var redAccent = buckets[4];
        var steel = buckets[5];
        var headlight = buckets[6];
        var taillight = buckets[7];
        var cabNum = buckets[8];
        var livery = buckets[9];
        var roofGrey = buckets[10];

        // Coordinate system:
        // +Y up, Y = 0 is top of rail (wheel contact)
        // +Z forward (front nose of car 1)
        // X = width (-1.48 to +1.48, total width 2.96m)
        // Let's build a 2-car articulated Øresundståg X31K trainset:
        // Car 1 (Lead Driving Car): z from +16.0 down to -2.0 (length 18.0m)
        // Articulation bellows: z from -2.0 to -2.8
        // Car 2 (Second Car): z from -2.8 down to -19.8 (length 17.0m)

        float halfW = 1.48f;
        float yFloor = 0.92f;
        float yRoof = 4.02f;

        // Cross-section profile of Øresundståg body
        var carProfile = MakeRoundedRectProfile(halfW, yFloor, yRoof, 0.26f, 0.52f, 6);

        // --- CAR 1 (LEAD CAR: z = -2.0 to +15.8) ---
        body.AddExtrudedProfileZ(carProfile, -2.0f, 15.8f, true, true);

        // Tapered nose transition from z=15.8 to z=16.15
        var noseCollar = MakeRoundedRectProfile(halfW - 0.04f, yFloor + 0.04f, yRoof - 0.04f, 0.26f, 0.50f, 6);
        charcoal.AddExtrudedProfileZ(noseCollar, 15.78f, 16.08f, true, false);

        // --- ICONIC RUBBER DIAPHRAGM NOSE ("GUMMITRYNE") ---
        // Thick rounded black rubber cushion ring around the front cab
        var rubberLoop = MakeRoundedRectProfile(1.24f, 1.18f, 3.74f, 0.34f, 0.44f, 7);
        rubber.AddRubberDiaphragmRing(rubberLoop, 16.22f, 0.24f, 0.40f, 14);

        // Recessed cab face inside the rubber ring (z = 16.18)
        var cabFaceProfile = MakeRoundedRectProfile(1.06f, 1.32f, 3.58f, 0.22f, 0.28f, 5);
        charcoal.AddExtrudedProfileZ(cabFaceProfile, 16.05f, 16.18f, true, false);

        // Front windshield (recessed slightly, z = 16.20)
        var windshieldProfile = MakeRoundedRectProfile(0.76f, 2.34f, 3.34f, 0.12f, 0.14f, 4);
        glass.AddExtrudedProfileZ(windshieldProfile, 16.16f, 16.21f, true, false);

        // Windshield black frame rim
        charcoal.AddBox(0f, 2.31f, 16.215f, 1.54f, 0.05f, 0.03f);
        charcoal.AddBox(0f, 3.36f, 16.215f, 1.54f, 0.05f, 0.03f);

        // Windshield wiper (diagonal arm resting on right side like photo)
        charcoal.AddStrut(new Vec3(0.18f, 2.38f, 16.24f), new Vec3(0.46f, 3.16f, 16.24f), 0.018f);
        charcoal.AddStrut(new Vec3(0.38f, 2.66f, 16.25f), new Vec3(0.52f, 3.20f, 16.25f), 0.015f);

        // Cab Number "4513" Decal right below windshield (z = 16.205)
        cabNum.AddQuad(
            new Vec3(-0.36f, 1.92f, 16.205f),
            new Vec3(0.36f, 1.92f, 16.205f),
            new Vec3(0.36f, 2.16f, 16.205f),
            new Vec3(-0.36f, 2.16f, 16.205f),
            0f, 0f, 1f, 1f
        );

        // Dual Headlights (lower) & Red Taillights (upper) on left & right of cab front
        foreach (float side in new float[] { -1f, 1f })
        {
            float lx = side * 0.62f;
            // Upper red taillight housing + glowing lens
            charcoal.AddCylinderZ(lx, 1.92f, 16.17f, 16.23f, 0.085f, 14);
            taillight.AddCylinderZ(lx, 1.92f, 16.22f, 16.245f, 0.062f, 14);

            // Lower headlight housing + glowing lens
            charcoal.AddCylinderZ(lx, 1.66f, 16.17f, 16.23f, 0.095f, 14);
            headlight.AddCylinderZ(lx, 1.66f, 16.22f, 16.245f, 0.070f, 14);
        }

        // Front lower apron / snowplow skirt & Scharfenberg coupler
        charcoal.AddBox(0f, 0.68f, 15.65f, 2.60f, 0.56f, 0.72f);
        // Angled lower plow
        charcoal.AddQuad(
            new Vec3(-1.26f, 0.36f, 15.85f),
            new Vec3(1.26f, 0.36f, 15.85f),
            new Vec3(1.30f, 0.90f, 16.05f),
            new Vec3(-1.30f, 0.90f, 16.05f)
        );
        // Coupler box & head
        steel.AddBox(0f, 0.88f, 16.28f, 0.54f, 0.24f, 0.42f);
        charcoal.AddCylinderZ(-0.18f, 0.88f, 16.38f, 16.54f, 0.055f, 10);
        charcoal.AddCylinderZ(0.18f, 0.88f, 16.38f, 16.54f, 0.055f, 10);
        steel.AddCylinderZ(0f, 0.88f, 16.40f, 16.58f, 0.07f, 12);

        // --- SIDE WINDOWS, DOORS, RED STRIPE & LIVERY ON CAR 1 ---
        Action<float, float, float> AddCarDetails = (float zStart, float zEnd, float isLead) =>
        {
            float xSurf = halfW + 0.008f;
            float xWin = halfW + 0.014f;
            float xAccent = halfW + 0.012f;

            foreach (float side in new float[] { -1f, 1f })
            {
                float sx = side * xSurf;
                float wx = side * xWin;
                float ax = side * xAccent;

                // Continuous dark window band
                float bandZ0 = zEnd + 0.45f;
                float bandZ1 = isLead > 0.5f ? zStart - 1.35f : zStart - 0.45f;
                charcoal.AddBox(side * (halfW - 0.02f), 2.52f, (bandZ0 + bandZ1) * 0.5f, 0.06f, 0.98f, bandZ1 - bandZ0);

                // Cab side door & window for lead car
                if (isLead > 0.5f)
                {
                    // Cab side window
                    glass.AddBox(side * (halfW - 0.015f), 2.58f, zStart - 0.72f, 0.06f, 0.84f, 0.78f);
                    // Cab door recess outline
                    charcoal.AddBox(side * (halfW - 0.02f), 2.02f, zStart - 0.72f, 0.05f, 2.05f, 0.88f);
                    glass.AddBox(side * (halfW - 0.01f), 2.58f, zStart - 0.72f, 0.06f, 0.80f, 0.68f);

                    // Side livery "øresundståg" on lower body
                    float lz0 = zStart - 5.2f;
                    float lz1 = zStart - 2.0f;
                    float ly0 = 1.24f;
                    float ly1 = 1.88f;
                    if (side > 0)
                    {
                        livery.AddQuad(
                            new Vec3(ax, ly0, lz1),
                            new Vec3(ax, ly0, lz0),
                            new Vec3(ax, ly1, lz0),
                            new Vec3(ax, ly1, lz1),
                            0f, 0f, 1f, 1f
                        );
                    }
                    else
                    {
                        livery.AddQuad(
                            new Vec3(ax, ly0, lz0),
                            new Vec3(ax, ly0, lz1),
                            new Vec3(ax, ly1, lz1),
                            new Vec3(ax, ly1, lz0),
                            0f, 0f, 1f, 1f
                        );
                    }
                }

                // Passenger sliding door near middle-rear of car with iconic RED vertical accent stripe
                float doorZ = isLead > 0.5f ? (zStart - 6.6f) : (zStart - 5.4f);
                // Dark grey door panel
                charcoal.AddBox(side * (halfW - 0.018f), 2.05f, doorZ, 0.06f, 2.18f, 1.38f);
                // Door glass panes
                glass.AddBox(side * (halfW - 0.01f), 2.48f, doorZ + 0.32f, 0.06f, 1.12f, 0.52f);
                glass.AddBox(side * (halfW - 0.01f), 2.48f, doorZ - 0.32f, 0.06f, 1.12f, 0.52f);
                // Iconic red diagonal/vertical stripe next to door (matches photo!)
                redAccent.AddBox(side * (halfW - 0.014f), 2.04f, doorZ + 0.78f, 0.06f, 2.18f, 0.16f);
                redAccent.AddBox(side * (halfW - 0.014f), 2.04f, doorZ - 0.78f, 0.06f, 2.18f, 0.16f);

                // Passenger windows along the rest of the car
                float[] winPositions = isLead > 0.5f
                    ? new float[] { zStart - 2.3f, zStart - 4.1f, zStart - 8.9f, zStart - 10.7f, zStart - 12.5f, zStart - 14.3f, zStart - 16.1f }
                    : new float[] { zStart - 1.5f, zStart - 3.3f, zStart - 7.7f, zStart - 9.5f, zStart - 11.3f, zStart - 13.1f, zStart - 14.9f };

                foreach (float wz in winPositions)
                {
                    if (wz > zEnd + 0.9f && wz < zStart - 1.0f)
                    {
                        glass.AddBox(side * (halfW - 0.012f), 2.52f, wz, 0.06f, 0.88f, 1.46f);
                    }
                }
            }
        };

        AddCarDetails(15.8f, -2.0f, 1f);

        // --- ARTICULATION BELLOWS (z = -2.0 to -2.8) ---
        var bellowsProfile = MakeRoundedRectProfile(halfW - 0.10f, yFloor + 0.10f, yRoof - 0.10f, 0.22f, 0.44f, 5);
        rubber.AddExtrudedProfileZ(bellowsProfile, -2.8f, -2.0f, false, false);
        // Pleat ribs on bellows
        for (float bz = -2.7f; bz <= -2.1f; bz += 0.15f)
        {
            charcoal.AddExtrudedProfileZ(MakeRoundedRectProfile(halfW - 0.06f, yFloor + 0.08f, yRoof - 0.08f, 0.22f, 0.44f, 5), bz - 0.02f, bz + 0.02f, false, false);
        }

        // --- CAR 2 (PASSENGER / INTERMEDIATE CAR: z = -2.8 to -19.8) ---
        body.AddExtrudedProfileZ(carProfile, -19.8f, -2.8f, true, true);
        AddCarDetails(-2.8f, -19.8f, 0f);

        // Rear gangway / end rubber frame on Car 2
        var rearLoop = MakeRoundedRectProfile(1.24f, 1.18f, 3.74f, 0.34f, 0.44f, 6);
        rubber.AddRubberDiaphragmRing(rearLoop, -20.02f, 0.22f, 0.34f, 12);
        charcoal.AddExtrudedProfileZ(cabFaceProfile, -20.0f, -19.78f, false, true);

        // --- ROOF EQUIPMENT (HVAC pods, shrouds, Pantograph) ---
        // Car 1 Roof HVAC
        roofGrey.AddBox(0f, 4.14f, 10.5f, 1.90f, 0.26f, 3.6f);
        roofGrey.AddBox(0f, 4.14f, 3.5f, 1.90f, 0.26f, 3.2f);
        // Car 2 Roof HVAC
        roofGrey.AddBox(0f, 4.14f, -12.5f, 1.90f, 0.26f, 3.6f);

        // Pantograph mounted near rear of Car 1 / front of Car 2 (z = -5.2)
        float pz = -5.2f;
        float py = 4.04f;
        // Base frame & ceramic insulators
        charcoal.AddBox(0f, py + 0.06f, pz, 1.20f, 0.08f, 1.40f);
        foreach (float ix in new float[] { -0.48f, 0.48f })
        {
            foreach (float iz in new float[] { pz - 0.55f, pz + 0.55f })
            {
                redAccent.AddCylinderY(ix, py, py + 0.16f, iz, 0.06f, 10);
            }
        }
        // Pantograph arms (single-arm Z-shape)
        steel.AddStrut(new Vec3(-0.35f, py + 0.16f, pz - 0.45f), new Vec3(-0.30f, py + 0.72f, pz + 0.55f), 0.032f);
        steel.AddStrut(new Vec3(0.35f, py + 0.16f, pz - 0.45f), new Vec3(0.30f, py + 0.72f, pz + 0.55f), 0.032f);
        steel.AddStrut(new Vec3(-0.30f, py + 0.72f, pz + 0.55f), new Vec3(-0.42f, py + 1.24f, pz - 0.30f), 0.024f);
        steel.AddStrut(new Vec3(0.30f, py + 0.72f, pz + 0.55f), new Vec3(0.42f, py + 1.24f, pz - 0.30f), 0.024f);
        // Crossbar & carbon collector bow
        steel.AddBox(0f, py + 1.26f, pz - 0.30f, 1.56f, 0.045f, 0.12f);
        charcoal.AddBox(0f, py + 1.30f, pz - 0.30f, 1.62f, 0.035f, 0.16f);
        // Horn tips
        steel.AddStrut(new Vec3(-0.78f, py + 1.26f, pz - 0.30f), new Vec3(-0.96f, py + 1.14f, pz - 0.30f), 0.018f);
        steel.AddStrut(new Vec3(0.78f, py + 1.26f, pz - 0.30f), new Vec3(0.96f, py + 1.14f, pz - 0.30f), 0.018f);

        // --- BOGIES & WHEELS (Wheels sit exactly at Y = 0.0) ---
        Action<float> AddBogie = (float bz) =>
        {
            float wheelR = 0.44f; // 880mm diameter railway wheel
            float axleY = wheelR; // Wheel bottom touches Y = 0.0 exactly!
            float halfGauge = 0.7175f; // Standard 1435mm gauge

            foreach (float az in new float[] { bz - 1.25f, bz + 1.25f })
            {
                // Axle shaft
                steel.AddCylinderX(-0.92f, 0.92f, axleY, az, 0.085f, 12);
                // Left & right wheels + flanges
                foreach (float side in new float[] { -1f, 1f })
                {
                    float wx0 = side > 0 ? halfGauge : -halfGauge - 0.135f;
                    float wx1 = side > 0 ? halfGauge + 0.135f : -halfGauge;
                    steel.AddCylinderX(wx0, wx1, axleY, az, wheelR, 20);
                    // Inner flange
                    float fx0 = side > 0 ? halfGauge - 0.025f : -halfGauge;
                    float fx1 = side > 0 ? halfGauge : -halfGauge + 0.025f;
                    steel.AddCylinderX(fx0, fx1, axleY, az, wheelR + 0.032f, 20);
                    // Outer axlebox
                    charcoal.AddBox(side * 0.98f, axleY, az, 0.24f, 0.28f, 0.32f);
                }
            }
            // Bogie side frames & bolster
            charcoal.AddBox(-0.96f, axleY + 0.18f, bz, 0.18f, 0.24f, 3.10f);
            charcoal.AddBox(0.96f, axleY + 0.18f, bz, 0.18f, 0.24f, 3.10f);
            charcoal.AddBox(0f, axleY + 0.28f, bz, 2.05f, 0.26f, 0.85f);
            // Primary coil springs
            foreach (float side in new float[] { -0.96f, 0.96f })
            {
                charcoal.AddCylinderY(side, axleY + 0.26f, yFloor + 0.02f, bz, 0.16f, 12);
            }
        };

        // 3 Bogies: Lead bogie, Jacobs articulated bogie, Rear bogie
        AddBogie(12.8f);
        AddBogie(-2.4f);
        AddBogie(-16.8f);

        // Underbody equipment boxes
        charcoal.AddBox(0f, 0.62f, 5.2f, 2.25f, 0.54f, 8.2f);
        charcoal.AddBox(0f, 0.62f, -9.6f, 2.25f, 0.54f, 8.0f);

        // --- WRITE GLB 2.0 BINARY ---
        byte[] cabPng = GenerateCabNumberPng();
        byte[] liveryPng = GenerateLiveryPng();

        WriteGlb(outputPath, buckets, cabPng, liveryPng);
    }

    static void PadTo4(MemoryStream ms, byte padByte = 0)
    {
        while ((ms.Length % 4) != 0) ms.WriteByte(padByte);
    }

    static void WriteGlb(string path, MeshBucket[] buckets, byte[] cabPng, byte[] liveryPng)
    {
        var bin = new MemoryStream();
        var bufferViews = new List<string>();
        var accessors = new List<string>();
        var primitives = new List<string>();

        Func<byte[], int, int> addBufferView = (byte[] data, int target) =>
        {
            PadTo4(bin, 0);
            int offset = (int)bin.Length;
            bin.Write(data, 0, data.Length);
            int idx = bufferViews.Count;
            string tStr = target > 0 ? ",\"target\":" + target : "";
            bufferViews.Add("{\"buffer\":0,\"byteOffset\":" + offset + ",\"byteLength\":" + data.Length + tStr + "}");
            return idx;
        };

        // Add image buffer views
        int bvCabImg = addBufferView(cabPng, 0);
        int bvLiveryImg = addBufferView(liveryPng, 0);

        foreach (var b in buckets)
        {
            if (b.Indices.Count == 0) continue;

            int vCount = b.Pos.Count / 3;
            float minX = float.MaxValue, minY = float.MaxValue, minZ = float.MaxValue;
            float maxX = float.MinValue, maxY = float.MinValue, maxZ = float.MinValue;
            for (int i = 0; i < vCount; i++)
            {
                float x = b.Pos[i * 3], y = b.Pos[i * 3 + 1], z = b.Pos[i * 3 + 2];
                if (x < minX) minX = x; if (x > maxX) maxX = x;
                if (y < minY) minY = y; if (y > maxY) maxY = y;
                if (z < minZ) minZ = z; if (z > maxZ) maxZ = z;
            }

            byte[] posBytes = new byte[b.Pos.Count * 4];
            Buffer.BlockCopy(b.Pos.ToArray(), 0, posBytes, 0, posBytes.Length);
            int bvPos = addBufferView(posBytes, 34962);

            byte[] normBytes = new byte[b.Norm.Count * 4];
            Buffer.BlockCopy(b.Norm.ToArray(), 0, normBytes, 0, normBytes.Length);
            int bvNorm = addBufferView(normBytes, 34962);

            byte[] uvBytes = new byte[b.UV.Count * 4];
            Buffer.BlockCopy(b.UV.ToArray(), 0, uvBytes, 0, uvBytes.Length);
            int bvUv = addBufferView(uvBytes, 34962);

            uint[] idxArr = new uint[b.Indices.Count];
            for (int i = 0; i < b.Indices.Count; i++) idxArr[i] = (uint)b.Indices[i];
            byte[] idxBytes = new byte[idxArr.Length * 4];
            Buffer.BlockCopy(idxArr, 0, idxBytes, 0, idxBytes.Length);
            int bvIdx = addBufferView(idxBytes, 34963);

            int accPos = accessors.Count;
            accessors.Add(string.Format(CultureInfo.InvariantCulture,
                "{{\"bufferView\":{0},\"componentType\":5126,\"count\":{1},\"type\":\"VEC3\",\"min\":[{2:F4},{3:F4},{4:F4}],\"max\":[{5:F4},{6:F4},{7:F4}]}}",
                bvPos, vCount, minX, minY, minZ, maxX, maxY, maxZ));

            int accNorm = accessors.Count;
            accessors.Add(string.Format(CultureInfo.InvariantCulture,
                "{{\"bufferView\":{0},\"componentType\":5126,\"count\":{1},\"type\":\"VEC3\"}}",
                bvNorm, vCount));

            int accUv = accessors.Count;
            accessors.Add(string.Format(CultureInfo.InvariantCulture,
                "{{\"bufferView\":{0},\"componentType\":5126,\"count\":{1},\"type\":\"VEC2\"}}",
                bvUv, vCount));

            int accIdx = accessors.Count;
            accessors.Add(string.Format(CultureInfo.InvariantCulture,
                "{{\"bufferView\":{0},\"componentType\":5125,\"count\":{1},\"type\":\"SCALAR\"}}",
                bvIdx, idxArr.Length));

            primitives.Add(string.Format(CultureInfo.InvariantCulture,
                "{{\"attributes\":{{\"POSITION\":{0},\"NORMAL\":{1},\"TEXCOORD_0\":{2}}},\"indices\":{3},\"material\":{4}}}",
                accPos, accNorm, accUv, accIdx, b.MaterialIndex));
        }

        PadTo4(bin, 0);
        byte[] binData = bin.ToArray();

        string materialsJson = "[" +
            // 0: Silver body
            "{\"name\":\"SilverBody\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.79,0.81,0.83,1.0],\"metallicFactor\":0.42,\"roughnessFactor\":0.34}}," +
            // 1: Black rubber nose
            "{\"name\":\"RubberNose\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.09,0.095,0.105,1.0],\"metallicFactor\":0.02,\"roughnessFactor\":0.86}}," +
            // 2: Dark charcoal
            "{\"name\":\"Charcoal\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.14,0.15,0.17,1.0],\"metallicFactor\":0.18,\"roughnessFactor\":0.54}}," +
            // 3: Tinted glass
            "{\"name\":\"WindowGlass\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.08,0.12,0.16,1.0],\"metallicFactor\":0.35,\"roughnessFactor\":0.07}}," +
            // 4: Red accent
            "{\"name\":\"RedAccent\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.80,0.13,0.15,1.0],\"metallicFactor\":0.12,\"roughnessFactor\":0.35}}," +
            // 5: Steel bogie/wheels
            "{\"name\":\"Steel\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.26,0.28,0.31,1.0],\"metallicFactor\":0.80,\"roughnessFactor\":0.34}}," +
            // 6: Headlight emissive
            "{\"name\":\"Headlight\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[1.0,0.97,0.88,1.0],\"metallicFactor\":0.0,\"roughnessFactor\":0.15},\"emissiveFactor\":[1.0,0.95,0.82]}," +
            // 7: Taillight emissive
            "{\"name\":\"Taillight\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.95,0.10,0.10,1.0],\"metallicFactor\":0.0,\"roughnessFactor\":0.20},\"emissiveFactor\":[1.0,0.06,0.06]}," +
            // 8: Cab number 4513
            "{\"name\":\"CabNumber4513\",\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":0},\"metallicFactor\":0.05,\"roughnessFactor\":0.5}}," +
            // 9: Side livery
            "{\"name\":\"SideLivery\",\"pbrMetallicRoughness\":{\"baseColorTexture\":{\"index\":1},\"metallicFactor\":0.32,\"roughnessFactor\":0.38}}," +
            // 10: Roof grey
            "{\"name\":\"RoofGrey\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.55,0.57,0.60,1.0],\"metallicFactor\":0.25,\"roughnessFactor\":0.55}}" +
        "]";

        string json = "{" +
            "\"asset\":{\"version\":\"2.0\",\"generator\":\"Oresundstag4513Builder\"}," +
            "\"scene\":0," +
            "\"scenes\":[{\"nodes\":[0]}]," +
            "\"nodes\":[{\"name\":\"Oresundstag_4513\",\"mesh\":0}]," +
            "\"meshes\":[{\"name\":\"Oresundstag_4513_Mesh\",\"primitives\":[" + string.Join(",", primitives.ToArray()) + "]}]," +
            "\"materials\":" + materialsJson + "," +
            "\"textures\":[{\"sampler\":0,\"source\":0},{\"sampler\":0,\"source\":1}]," +
            "\"samplers\":[{\"magFilter\":9729,\"minFilter\":9987,\"wrapS\":33071,\"wrapT\":33071}]," +
            "\"images\":[{\"bufferView\":" + bvCabImg + ",\"mimeType\":\"image/png\"},{\"bufferView\":" + bvLiveryImg + ",\"mimeType\":\"image/png\"}]," +
            "\"accessors\":[" + string.Join(",", accessors.ToArray()) + "]," +
            "\"bufferViews\":[" + string.Join(",", bufferViews.ToArray()) + "]," +
            "\"buffers\":[{\"byteLength\":" + binData.Length + "}]" +
        "}";

        byte[] jsonBytesRaw = Encoding.UTF8.GetBytes(json);
        int jsonPad = (4 - (jsonBytesRaw.Length % 4)) % 4;
        byte[] jsonBytes = new byte[jsonBytesRaw.Length + jsonPad];
        Array.Copy(jsonBytesRaw, jsonBytes, jsonBytesRaw.Length);
        for (int i = 0; i < jsonPad; i++) jsonBytes[jsonBytesRaw.Length + i] = 0x20; // space

        int totalLen = 12 + 8 + jsonBytes.Length + 8 + binData.Length;

        using (var fs = new FileStream(path, FileMode.Create, FileAccess.Write))
        using (var bw = new BinaryWriter(fs))
        {
            bw.Write((uint)0x46546C67); // glTF
            bw.Write((uint)2);          // version 2
            bw.Write((uint)totalLen);

            bw.Write((uint)jsonBytes.Length);
            bw.Write((uint)0x4E4F534A); // JSON
            bw.Write(jsonBytes);

            bw.Write((uint)binData.Length);
            bw.Write((uint)0x004E4942); // BIN
            bw.Write(binData);
        }

        Console.WriteLine("Wrote GLB: " + path + " (" + totalLen + " bytes, " + primitives.Count + " primitives)");
    }
}
"@

Add-Type -TypeDefinition $csharpCode -Language CSharp -ReferencedAssemblies System.Drawing
[OresundstagBuilder]::Build($glbPath)
