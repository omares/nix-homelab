# Upstream requires Python < 3.14 and pins python-roborock==4.20.0.
{
  lib,
  python313Packages,
  fetchFromGitHub,
  fetchPypi,
}:
let
  python-roborock = python313Packages.python-roborock.overridePythonAttrs (old: rec {
    version = "4.20.0";
    src = fetchPypi {
      pname = "python_roborock";
      inherit version;
      hash = "sha256-54FqxtpLvjZAsU1Ckx9elHhlVgemdqjxc94Q6PEEp64=";
    };
    dependencies = old.dependencies ++ [
      python313Packages.click
      python313Packages.click-shell
    ];
    # The PyPI sdist ships without the test suite.
    doCheck = false;
  });
in
python313Packages.buildPythonApplication rec {
  pname = "roborock-local-server";
  version = "1.2.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Python-roborock";
    repo = "local_roborock_server";
    tag = "v${version}";
    hash = "sha256-hscJr2Z217dTKaeR2PihZucqwV1lKO6q2KMYgZuap2w=";
  };

  build-system = [ python313Packages.hatchling ];

  pythonRelaxDeps = [
    "cryptography"
    "gmpy2"
  ];

  dependencies = with python313Packages; [
    aiohttp
    cryptography
    fastapi
    gmpy2
    pycryptodome
    python-multipart
    uvicorn
    python-roborock
  ];

  nativeCheckInputs = with python313Packages; [
    httpx
    pytest-asyncio
    pytestCheckHook
    pyyaml
  ];

  pythonImportsCheck = [ "roborock_local_server.server" ];

  meta = {
    description = "Local Roborock server stack replacing the Roborock cloud";
    homepage = "https://github.com/Python-roborock/local_roborock_server";
    license = lib.licenses.mit;
    mainProgram = "roborock-local-server";
  };
}
