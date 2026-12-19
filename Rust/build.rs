use protox::prost::Message;

fn main() {
    println!("cargo:rerun-if-changed=proto/remote.proto");
    let schema = protox::compile(["proto/remote.proto"], ["proto"]).expect("invalid protocol");
    let path = std::path::PathBuf::from(std::env::var_os("OUT_DIR").unwrap());
    std::fs::write(path.join("schema.bin"), schema.encode_to_vec()).unwrap();
}
