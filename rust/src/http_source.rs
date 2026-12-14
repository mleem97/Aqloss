use std::io::{self, Read, Seek, SeekFrom};

use anyhow::Result;
use symphonia::core::io::MediaSource;
use ureq::Agent;

/// Seekable HTTP(S) media source built on range requests, so tracks from a
/// media server (Jellyfin, Plex, Emby, Navidrome, ...) decode like local files.
pub struct HttpSource {
    url: String,
    agent: Agent,
    pos: u64,
    len: Option<u64>,
    reader: Option<ureq::BodyReader<'static>>,
}

impl HttpSource {
    pub fn open(url: &str) -> Result<Self> {
        let mut source = Self {
            url: url.to_string(),
            agent: Agent::new_with_defaults(),
            pos: 0,
            len: None,
            reader: None,
        };
        source
            .open_range()
            .map_err(|e| anyhow::anyhow!("http open failed: {e}"))?;
        Ok(source)
    }

    fn open_range(&mut self) -> io::Result<()> {
        let range = format!("bytes={}-", self.pos);
        let resp = self
            .agent
            .get(&self.url)
            .header("Range", range)
            .call()
            .map_err(io::Error::other)?;

        let status = resp.status();
        let total = resp
            .headers()
            .get("content-range")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.rsplit('/').next())
            .and_then(|v| v.parse::<u64>().ok());
        if let Some(total) = total {
            self.len = Some(total);
        } else if status == 200 {
            if let Some(len) = resp.body().content_length() {
                self.len = Some(len);
            }
        }

        let mut reader = resp.into_body().into_reader();
        if status == 200 && self.pos > 0 {
            // Server ignored the range request: skip to the wanted offset.
            let skipped = io::copy(&mut (&mut reader).take(self.pos), &mut io::sink())?;
            if skipped != self.pos {
                return Err(io::Error::other("http source ended while seeking"));
            }
        }
        self.reader = Some(reader);
        Ok(())
    }
}

impl Read for HttpSource {
    fn read(&mut self, buf: &mut [u8]) -> io::Result<usize> {
        if buf.is_empty() {
            return Ok(0);
        }
        if self.reader.is_none() {
            if let Some(len) = self.len {
                if self.pos >= len {
                    return Ok(0);
                }
            }
            self.open_range()?;
        }
        let n = match self.reader.as_mut() {
            Some(reader) => reader.read(buf)?,
            None => 0,
        };
        if n == 0 {
            self.reader = None;
        } else {
            self.pos += n as u64;
        }
        Ok(n)
    }
}

impl Seek for HttpSource {
    fn seek(&mut self, from: SeekFrom) -> io::Result<u64> {
        let target = match from {
            SeekFrom::Start(n) => n as i64,
            SeekFrom::Current(n) => self.pos as i64 + n,
            SeekFrom::End(n) => match self.len {
                Some(len) => len as i64 + n,
                None => return Err(io::Error::other("unknown http source length")),
            },
        };
        if target < 0 {
            return Err(io::Error::other("negative http seek"));
        }
        let target = target as u64;
        if target != self.pos {
            self.pos = target;
            self.reader = None;
        }
        Ok(self.pos)
    }
}

impl MediaSource for HttpSource {
    fn is_seekable(&self) -> bool {
        self.len.is_some()
    }

    fn byte_len(&self) -> Option<u64> {
        self.len
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::{BufRead, BufReader, Write};
    use std::net::TcpListener;
    use std::thread;

    fn wav_bytes() -> Vec<u8> {
        let rate: u32 = 8000;
        let frames: u32 = 8000;
        let data = vec![0u8; frames as usize * 2];
        let fmt = {
            let mut v = Vec::new();
            v.extend_from_slice(&1u16.to_le_bytes()); // PCM
            v.extend_from_slice(&1u16.to_le_bytes()); // mono
            v.extend_from_slice(&rate.to_le_bytes());
            v.extend_from_slice(&(rate * 2).to_le_bytes());
            v.extend_from_slice(&2u16.to_le_bytes());
            v.extend_from_slice(&16u16.to_le_bytes());
            v
        };
        let mut chunk = Vec::new();
        chunk.extend_from_slice(b"WAVE");
        chunk.extend_from_slice(b"fmt ");
        chunk.extend_from_slice(&(fmt.len() as u32).to_le_bytes());
        chunk.extend_from_slice(&fmt);
        chunk.extend_from_slice(b"data");
        chunk.extend_from_slice(&(data.len() as u32).to_le_bytes());
        chunk.extend_from_slice(&data);
        let mut out = Vec::new();
        out.extend_from_slice(b"RIFF");
        out.extend_from_slice(&(chunk.len() as u32).to_le_bytes());
        out.extend_from_slice(&chunk);
        out
    }

    fn serve(data: Vec<u8>) -> u16 {
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let port = listener.local_addr().unwrap().port();
        thread::spawn(move || {
            for stream in listener.incoming() {
                let Ok(mut stream) = stream else { break };
                let data = data.clone();
                thread::spawn(move || {
                    let mut reader = BufReader::new(stream.try_clone().unwrap());
                    let mut line = String::new();
                    let _ = reader.read_line(&mut line);
                    let mut start: u64 = 0;
                    let mut ranged = false;
                    loop {
                        let mut h = String::new();
                        if reader.read_line(&mut h).unwrap_or(0) == 0 || h == "\r\n" {
                            break;
                        }
                        if let Some(v) = h
                            .strip_prefix("Range: bytes=")
                            .or_else(|| h.strip_prefix("range: bytes="))
                        {
                            if let Some(s) = v.split('-').next() {
                                if let Ok(s) = s.trim().parse::<u64>() {
                                    start = s;
                                    ranged = true;
                                }
                            }
                        }
                    }
                    let end = data.len() as u64 - 1;
                    let body = &data[start as usize..=end as usize];
                    let header = if ranged {
                        format!(
                            "HTTP/1.1 206 Partial Content\r\nContent-Length: {}\r\nContent-Range: bytes {}-{}/{}\r\nConnection: close\r\n\r\n",
                            body.len(), start, end, data.len()
                        )
                    } else {
                        format!(
                            "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                            body.len()
                        )
                    };
                    let _ = stream.write_all(header.as_bytes());
                    let _ = stream.write_all(body);
                });
            }
        });
        port
    }

    #[test]
    fn reads_and_seeks_over_http() {
        let wav = wav_bytes();
        let len = wav.len() as u64;
        let port = serve(wav.clone());
        let mut src = HttpSource::open(&format!("http://127.0.0.1:{port}/track.wav")).unwrap();
        assert_eq!(src.byte_len(), Some(len));
        assert!(src.is_seekable());

        let mut buf = [0u8; 64];
        src.read_exact(&mut buf).unwrap();
        assert_eq!(&buf[..], &wav[..64]);

        src.seek(SeekFrom::Start(1000)).unwrap();
        let mut buf2 = [0u8; 64];
        src.read_exact(&mut buf2).unwrap();
        assert_eq!(&buf2[..], &wav[1000..1064]);
    }

    #[test]
    fn decodes_a_streamed_wav() {
        let port = serve(wav_bytes());
        let decoder =
            crate::decoder::Decoder::open(&format!("http://127.0.0.1:{port}/track.wav"), false)
                .unwrap();
        assert!(decoder.duration_secs() > 0.5);
    }
}
