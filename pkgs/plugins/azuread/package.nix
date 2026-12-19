{
  lib,
  mkTerraformBridgeProvider,
}:
mkTerraformBridgeProvider rec {
  owner = "pulumi";
  repo = "pulumi-azuread";
  version = "6.11.4";
  rev = "v${version}";
  hash = "sha256-eQR+ZPExkr6NrxjA3ksMYQ1WAz4Rw6meb08R+BMtiss=";
  vendorHash = "sha256-BjbJigBtlUMr8RY7+yEvXmu0gycpINx5tlNnVKPkYT4=";
  cmdGen = "pulumi-tfgen-azuread";
  cmdRes = "pulumi-resource-azuread";
  extraLdflags = [
    "-X github.com/pulumi/${repo}/provider/v6/pkg/version.Version=v${version}"
  ];
  meta = {
    description = "A Microsoft Azure Active Directory (Azure AD) Pulumi resource package";
    mainProgram = "pulumi-resource-azuread";
    homepage = "https://github.com/pulumi/pulumi-azuread";
    license = lib.licenses.asl20;
  };
}
