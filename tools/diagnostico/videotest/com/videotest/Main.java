package com.videotest;

import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import java.nio.ByteBuffer;

public class Main {
    static final long DEADLINE_NS = 15_000_000_000L; // 15 s

    static String hex(byte[] b) { return ""; }

    public static void main(String[] args) throws Exception {
        String path = args.length > 0 ? args[0] : "/data/local/tmp/test.mp4";
        System.out.println("=== Video test mocha: " + path + " ===");
        try { android.os.Looper.prepare(); } catch (Throwable t) {}

        MediaExtractor ex = new MediaExtractor();
        ex.setDataSource(path);
        int n = ex.getTrackCount();
        System.out.println("[1] tracks: " + n);
        int vTrack = -1, aTrack = -1;
        MediaFormat vFmt = null, aFmt = null;
        for (int i = 0; i < n; i++) {
            MediaFormat f = ex.getTrackFormat(i);
            String mime = f.getString(MediaFormat.KEY_MIME);
            System.out.println("[1]   track " + i + ": " + mime
                + (f.containsKey(MediaFormat.KEY_WIDTH) ? " " + f.getInteger(MediaFormat.KEY_WIDTH) + "x" + f.getInteger(MediaFormat.KEY_HEIGHT) : "")
                + " dur=" + f.getLong(MediaFormat.KEY_DURATION));
            if (mime != null && mime.startsWith("video/") && vTrack < 0) { vTrack = i; vFmt = f; }
            if (mime != null && mime.startsWith("audio/") && aTrack < 0) { aTrack = i; aFmt = f; }
        }

        String forcedCodec = args.length > 1 ? args[1] : null;
        if (vTrack >= 0) decodeTrack(ex, vTrack, vFmt, "VIDEO", forcedCodec);
        if (aTrack >= 0) decodeTrack(ex, aTrack, aFmt, "AUDIO", null);
        ex.release();
        System.out.println("=== fin ===");
    }

    static void decodeTrack(MediaExtractor ex, int track, MediaFormat fmt, String label, String forcedCodec) {
        System.out.println("[2] " + label + ": decodificando track " + track + " (" + fmt.getString(MediaFormat.KEY_MIME) + ")");
        MediaCodec codec = null;
        int frames = 0;
        try {
            ex.selectTrack(track);
            codec = forcedCodec != null ? MediaCodec.createByCodecName(forcedCodec)
                    : MediaCodec.createDecoderByType(fmt.getString(MediaFormat.KEY_MIME));
            codec.configure(fmt, null, null, 0);
            System.out.println("[3] codec elegido: " + codec.getCodecInfo().getName()
                + " | isEncrypted=" + codec.getCodecInfo().isHardwareAccelerated());
            codec.start();
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            boolean inputEos = false, done = false;
            long end = System.nanoTime() + DEADLINE_NS;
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
                    if ((info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && info.size > 0) frames++;
                    codec.releaseOutputBuffer(outBuf, false);
                    outBuf = codec.dequeueOutputBuffer(info, 0);
                }
                if (inputEos) {
                    int pending = codec.dequeueOutputBuffer(info, 0);
                    if (pending < 0) {
                        // drena lo que quede
                        boolean more = false;
                        int ob;
                        while ((ob = codec.dequeueOutputBuffer(info, 0)) >= 0) {
                            if ((info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 && info.size > 0) frames++;
                            codec.releaseOutputBuffer(ob, false);
                            more = true;
                        }
                        if (!more) done = true;
                    }
                }
            }
            System.out.println("[4] " + label + " OK: " + frames + " unidades decodificadas" + (done ? "" : " (timeout)"));
        } catch (Throwable t) {
            System.out.println("[4] " + label + " FAIL: " + t);
            StackTraceElement[] st = t.getStackTrace();
            for (int i = 0; i < Math.min(8, st.length); i++) System.out.println("     at " + st[i]);
            Throwable c = t; while (c.getCause() != null) { c = c.getCause(); System.out.println("     caused by: " + c); }
        } finally {
            if (codec != null) { try { codec.stop(); } catch (Throwable t) {} try { codec.release(); } catch (Throwable t) {} }
        }
    }
}
