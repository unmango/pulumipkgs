{
  lib,
  mkTerraformBridgeProvider,
}:
mkTerraformBridgeProvider rec {
  owner = "pulumi";
  repo = "pulumi-random";
  version = "4.21.7";
  rev = "v${version}";
  hash = "sha256-2OwmqdkS+GJ52NtQmhjJ8JbH+bSYoS0eef7VoBnSDr0=";
  vendorHash = "sha256-/g0zJebRO1NepcbID0Uy9MtUkkIAkh4Kt3MOJtcfCCY=";
  cmdGen = "pulumi-tfgen-random";
  cmdRes = "pulumi-resource-random";
  extraLdflags = [
    "-X github.com/pulumi/${repo}/provider/v4/pkg/version.Version=v${version}"
  ];
  meta = {
    description = "Pulumi provider that safely enables randomness for resources";
    mainProgram = "pulumi-resource-random";
    homepage = "https://github.com/pulumi/pulumi-random";
    license = lib.licenses.asl20;
  };
}
