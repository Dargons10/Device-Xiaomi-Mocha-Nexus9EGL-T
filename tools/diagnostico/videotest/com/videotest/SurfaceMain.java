package com.videotest;

import android.graphics.SurfaceTexture;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.view.Surface;
import java.nio.ByteBuffer;

public class SurfaceMain {
    public static void main(String[] args) throws Exception {
        String path = args.length > 0 ? args[0] : "/data/local/tmp/test.mp4";
        System.out.println("=== Surface-mode test: " + path + " ===");
        try { android.os.Looper.prepare(); } catch (Throwable t) {}

        MediaExtractor ex = new MediaExtractor();
        ex.setDataSource(path);
        int vTrack = -1; MediaFormat vFmt = null;
        for (int i = 0; i < ex.getTrackCount(); i++) {
            MediaFormat f = ex.getTrackFormat(i);
            String mime = f.getString(MediaFormat.KEY_MIME);
            if (mime != null && mime.startsWith("video/")) { vTrack = i; vFmt = f; break; }
        }
        if (vTrack < 0) { System.out.println("[!] sin track video"); return; }
        ex.selectTrack(vTrack);

        SurfaceTexture st = null; Surface surf = null; MediaCodec codec = null;
        try {
            st = new SurfaceTexture(0);
            surf = new Surface(st);
            System.out.println("[1] SurfaceTexture+Surface OK");
        } catch (Throwable t) {
            System.out.println("[1] Surface FAIL: " + t);
            return;
        }

        int frames = 0, rendered = 0;
        try {
            codec = MediaCodec.createDecoderByType(vFmt.getString(MediaFormat.KEY_MIME));
            System.out.println("[2] codec: " + codec.getCodecInfo().getName());
            codec.configure(vFmt, surf, null, 0);
            codec.start();
            System.out.println("[3] configure+start OK (Surface mode)");
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            boolean inputEos = false, done = false;
            long end = System.nanoTime() + 20_000_000_000L;
            while (!done && System.nanoTime() < end) {
                if (!inputEos) {
                    int inBuf = codec.dequeueInputBuffer(10000);
                    if (inBuf >= 0) {
                        ByteBuffer buf = codec.getInputBuffer(inBuf);
                        int size = ex.readSampleData(buf, 0);
                        if (size < 0) {
                            codec.queueInputBuffer(inBuf, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
                            inputEos = true;
                        } else {
                            codec.queueInputBuffer(inBuf, 0, size, ex.getSampleTime(), 0);
                            ex.advance();
                        }
                    }
                }
                int outBuf = codec.dequeueOutputBuffer(info, 10000);
                while (outBuf >= 0) {
                    if ((info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && info.size > 0) {
                        frames++;
                        codec.releaseOutputBuffer(outBuf, true);
                        rendered++;
                    } else {
                        codec.releaseOutputBuffer(outBuf, false);
                    }
                    outBuf = codec.dequeueOutputBuffer(info, 0);
                }
                if (inputEos && frames > 0) {
                    int ob = codec.dequeueOutputBuffer(info, 0);
                    if (ob < 0) done = true;
                }
            }
            System.out.println("[4] Surface mode OK: " + frames + " frames decodificados, " + rendered + " renderizados" + (done ? "" : " (timeout)"));
        } catch (Throwable t) {
            System.out.println("[4] Surface mode FAIL: " + t);
            StackTraceElement[] st2 = t.getStackTrace();
            for (int i = 0; i < Math.min(6, st2.length); i++) System.out.println("     at " + st2[i]);
        } finally {
            if (codec != null) { try { codec.stop(); } catch (Throwable t) {} try { codec.release(); } catch (Throwable t) {} }
            try { if (surf != null) surf.release(); } catch (Throwable t) {}
            try { if (st != null) st.release(); } catch (Throwable t) {}
        }
        System.out.println("=== fin ===");
    }
}
