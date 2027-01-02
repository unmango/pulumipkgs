{
  lib,
  mkTerraformBridgeProvider,
}:
mkTerraformBridgeProvider rec {
  owner = "pulumi";
  repo = "pulumi-tls";
  version = "5.6.4";
  rev = "v${version}";
  hash = "sha256-fd34FColrfbrpsLHjjagW0fBJJRSsTIVQpw85c/uy3I=";
  vendorHash = "sha256-vrRzfBQsZlhO2Geaa47WNbdwkSWw2mp2g5luybMhtLA=";
  cmdGen = "pulumi-tfgen-tls";
  cmdRes = "pulumi-resource-tls";
  extraLdflags = [
    "-X github.com/pulumi/${repo}/provider/v5/pkg/version.Version=v${version}"
  ];
  meta = {
    description = "Pulumi provider for generating self-signed certificates and other TLS/PKI-related resources";
    mainProgram = "pulumi-resource-tls";
    homepage = "https://github.com/pulumi/pulumi-tls";
    license = lib.licenses.asl20;
  };
}
