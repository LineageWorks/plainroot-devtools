"""Run IDE provider adapters as new processes over an already-populated keyring."""
import sys

from keyring_fixture import Keyring, attributes, check_client


def verify(openai, github, fixture):
    keyring = Keyring()
    name = "migration"
    openai_item = keyring.seed(attributes("openai-api-key", name), b"legacy-openai")
    github_item = keyring.seed(attributes("github-personal-access-token", name), b"legacy-github")

    check_client(openai, "", "--auth-replace", fixture=fixture, scenario="legacy-original")
    assert list(keyring.items) == [openai_item, github_item]
    assert keyring.items[openai_item]["value"] == b"replacement"
    assert keyring.items[github_item]["value"] == b"legacy-github"

    check_client(openai, "", "--auth-use", fixture=fixture, scenario="legacy-replacement")
    check_client(github, "", "--auth-migration", fixture=fixture, scenario="legacy-original")
    check_client(openai, "", "--auth-remove", fixture=fixture, scenario="no-legacy")
    assert list(keyring.items) == [github_item]
    check_client(github, "", "--auth-migration", fixture=fixture, scenario="legacy-original")
    print("IDE provider paths accepted both legacy items, used a replacement after restart, and isolated removal.")


if __name__ == "__main__":
    verify(*sys.argv[1:])
