pub mod noise {
    pub mod chunk;
    pub mod session;
}

use noise::session::Session;
use prost_reflect::{
    DescriptorPool, DynamicMessage, MessageDescriptor, SerializeOptions, prost::Message,
};
use std::{io::Read, sync::OnceLock};

uniffi::setup_scaffolding!();

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum WireFailure {
    #[error("Noise channel failed")]
    Channel,
    #[error("Unexpected bridge identity")]
    Identity,
    #[error("Invalid V3 frame")]
    Frame,
}

impl From<noise::session::NoiseError> for WireFailure {
    fn from(_: noise::session::NoiseError) -> Self {
        Self::Channel
    }
}

fn schema() -> MessageDescriptor {
    static SCHEMA: OnceLock<MessageDescriptor> = OnceLock::new();
    SCHEMA
        .get_or_init(|| {
            DescriptorPool::decode(
                include_bytes!(concat!(env!("OUT_DIR"), "/schema.bin")).as_slice(),
            )
            .expect("compiled schema")
            .get_message_by_name("sidekick.v1.Frame")
            .expect("Frame")
        })
        .clone()
}

fn encode(json: &str) -> Result<Vec<u8>, WireFailure> {
    let mut deserializer = serde_json::Deserializer::from_str(json);
    let frame =
        DynamicMessage::deserialize(schema(), &mut deserializer).map_err(|_| WireFailure::Frame)?;
    deserializer.end().map_err(|_| WireFailure::Frame)?;
    Ok(frame.encode_to_vec())
}

fn decode(bytes: &[u8]) -> Result<String, WireFailure> {
    let mut expanded = Vec::new();
    let raw = if bytes.starts_with(&[31, 139]) {
        flate2::read::GzDecoder::new(bytes)
            .take(noise::chunk::MAX_FRAME_SIZE as u64 + 1)
            .read_to_end(&mut expanded)
            .map_err(|_| WireFailure::Frame)?;
        if expanded.len() > noise::chunk::MAX_FRAME_SIZE {
            return Err(WireFailure::Frame);
        }
        &expanded[..]
    } else {
        bytes
    };
    let frame = DynamicMessage::decode(schema(), raw).map_err(|_| WireFailure::Frame)?;
    let mut result = Vec::new();
    frame
        .serialize_with_options(
            &mut serde_json::Serializer::new(&mut result),
            &SerializeOptions::new()
                .use_proto_field_name(true)
                .use_enum_numbers(true),
        )
        .map_err(|_| WireFailure::Frame)?;
    String::from_utf8(result).map_err(|_| WireFailure::Frame)
}

#[derive(uniffi::Object)]
pub struct Tunnel {
    session: Session,
    pinned: Vec<u8>,
}

#[uniffi::export]
impl Tunnel {
    #[uniffi::constructor]
    pub fn new(
        secret: Vec<u8>,
        pinned: Vec<u8>,
        psk: Option<Vec<u8>>,
    ) -> Result<Self, WireFailure> {
        let key: &[u8; 32] = secret
            .as_slice()
            .try_into()
            .map_err(|_| WireFailure::Identity)?;
        if pinned.len() != 32 {
            return Err(WireFailure::Identity);
        }
        let session = match psk {
            Some(psk) => Session::new_xxpsk3(true, key, &psk)?,
            None => Session::new_kk(true, key, &pinned)?,
        };
        Ok(Self { session, pinned })
    }

    pub fn begin(&self) -> Result<Vec<u8>, WireFailure> {
        Ok(self.session.write_handshake(&[])?.0)
    }

    pub fn finish(&self, packet: Vec<u8>) -> Result<Option<Vec<u8>>, WireFailure> {
        let (_, done) = self.session.read_handshake(&packet)?;
        let response = if done {
            None
        } else {
            Some(self.session.write_handshake(&[])?.0)
        };
        if !self.session.is_ready() || self.session.remote_static() != self.pinned {
            return Err(WireFailure::Identity);
        }
        Ok(response)
    }

    pub fn seal(&self, json: String) -> Result<Vec<Vec<u8>>, WireFailure> {
        if self.session.remote_static() != self.pinned {
            return Err(WireFailure::Identity);
        }
        Ok(self.session.encrypt_frame(&encode(&json)?)?)
    }

    pub fn open(&self, packet: Vec<u8>) -> Result<Option<String>, WireFailure> {
        if self.session.remote_static() != self.pinned {
            return Err(WireFailure::Identity);
        }
        self.session
            .decrypt_chunk(&packet)?
            .map(|b| decode(&b))
            .transpose()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{Value, json};

    fn pair(psk: Option<Vec<u8>>, mismatch: bool) -> Result<(Tunnel, Session), WireFailure> {
        let keys = || {
            snow::Builder::new("Noise_KK_25519_ChaChaPoly_BLAKE2s".parse().unwrap())
                .generate_keypair()
                .unwrap()
        };
        let phone = keys();
        let bridge = keys();
        let server_key = bridge.private.as_slice().try_into().unwrap();
        let server = match &psk {
            Some(secret) => Session::new_xxpsk3(false, server_key, secret)?,
            None => Session::new_kk(false, server_key, &phone.public)?,
        };
        let client = Tunnel::new(
            phone.private,
            if mismatch {
                keys().public
            } else {
                bridge.public
            },
            psk,
        )?;
        server.read_handshake(&client.begin()?)?;
        if let Some(reply) = client.finish(server.write_handshake(&[])?.0)? {
            server.read_handshake(&reply)?;
        }
        assert!(server.is_ready());
        Ok((client, server))
    }

    #[test]
    fn exchange() -> Result<(), WireFailure> {
        for psk in [None, Some(vec![5; 32])] {
            let (client, server) = pair(psk, false)?;
            let request = json!({"version":3,"id":"1","input":{"text":"hi".repeat(70000),"session_id":"s","submit":true}});
            let packets = client.seal(request.to_string())?;
            assert!(packets.len() > 1);
            let mut complete = None;
            for packet in packets {
                complete = server.decrypt_chunk(&packet)?;
            }
            assert_eq!(
                serde_json::from_str::<Value>(&decode(&complete.unwrap())?).unwrap(),
                request
            );
            let reply = json!({"version":3,"reply_to":"1","id":"3","ack":{}});
            let packet = server
                .encrypt_frame(&encode(&reply.to_string())?)?
                .remove(0);
            let json = client.open(packet.clone())?.unwrap();
            assert_eq!(serde_json::from_str::<Value>(&json).unwrap(), reply);
            assert!(client.open(packet).is_err());
        }
        Ok(())
    }

    #[test]
    fn rig_request_and_snapshot_round_trip() -> Result<(), WireFailure> {
        for frame in [
            json!({"version":3,"id":"5","rig":{"cwd":"/test","action":"send","mode":"auto","skill":"example","tool_policy":"read"}}),
            json!({"version":3,"reply_to":"5","rig_resp":{"phase":"idle","skills":[{"name":"example","description":"test skill"}]}}),
            json!({"version":3,"id":"4","rig":{"cwd":"/test","action":"approve","turn_id":"turn-456","tool_policy":"review","approval_id":"proposal"}}),
            json!({"version":3,"reply_to":"4","rig_resp":{"phase":"approval","tool_policy":"review","active_tool":"edit","approval_id":"proposal","approval_preview":"synthetic"}}),
            json!({"version":3,"id":"3","rig":{"cwd":"/test","action":"promote","turn_id":"turn-123","session_id":"sid","conversation_id":"conv"}}),
            json!({"version":3,"reply_to":"3","rig_resp":{"phase":"idle","suggestions":["synthetic"],"calls":[{"turn_id":"turn-123","session_id":"sid","conversation_id":"conv","status":"independent"}]}}),
        ] {
            let wire = encode(&frame.to_string())?;
            assert_eq!(serde_json::from_str::<Value>(&decode(&wire)?).unwrap(), frame);
        }
        Ok(())
    }

    #[test]
    fn desktop_and_terminal_frames() -> Result<(), WireFailure> {
        for frame in [
            json!({"version":3,"id":"3","subscribe":{"session_id":"term","streams":[4]}}),
            json!({"version":3,"event":{"session_id":"term","event_seq":"1","pty_output":{"data":"G1szMW0=","cols":80,"rows":24,"reset":true}}}),
            json!({"version":3,"id":"5","pty_write":{"session_id":"term","data":"Aw=="}}),
            json!({"version":3,"id":"6","pty_resize":{"session_id":"term","cols":110,"rows":32}}),
            json!({"version":3,"id":"7","desktop_preview":{"token":"test","action":"answer","answer":"v=0","ice":["candidate:1"]}}),
            json!({"version":3,"reply_to":"7","desktop_preview_resp":{"state":"live","source_count":2,"remembered":true}}),
        ] {
            let wire = encode(&frame.to_string())?;
            assert_eq!(
                serde_json::from_str::<Value>(&decode(&wire)?).unwrap(),
                frame
            );
        }
        Ok(())
    }

    #[test]
    fn reject_wrong_identity() {
        assert!(matches!(
            pair(Some(vec![1; 32]), true),
            Err(WireFailure::Identity)
        ));
    }
}
