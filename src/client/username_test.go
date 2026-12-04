package client

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"testing"
)

func TestReadUsernameInfo(t *testing.T) {
	dir := t.TempDir()
	data := filepath.Join(dir, "data")
	os.MkdirAll(data, 0700)
	os.WriteFile(filepath.Join(data, "accounts.json"), []byte(`{"accounts":[{"path":"123","environment":"LIVE","number":null,"uuid":"c0ffee00-1270-4dfc-8b14-95635d60713c"}],"version":2}`), 0600)
	entropy := make([]byte, 32)
	for i := range entropy {
		entropy[i] = byte(i)
	}
	os.WriteFile(filepath.Join(data, "123"), []byte(`{"version":11,"username":"helper.42","usernameLinkEntropy":"`+base64.StdEncoding.EncodeToString(entropy)+`","usernameLinkServerId":"00112233-4455-6677-8899-aabbccddeeff"}`), 0600)

	info, err := readUsernameInfo(dir, "C0FFEE00-1270-4DFC-8B14-95635D60713C")
	if err != nil {
		t.Fatal(err)
	}
	if info.Username != "helper.42" {
		t.Fatalf("username = %q", info.Username)
	}
	// entropy 00..1f followed by server id 00112233..ff, base64url without padding
	want := "https://signal.me/#eu/AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8AESIzRFVmd4iZqrvM3e7_"
	if info.UsernameLink != want {
		t.Fatalf("link = %q, want %q", info.UsernameLink, want)
	}
	if _, err := UsernameLinkQrCode(info.UsernameLink, 256); err != nil {
		t.Fatal(err)
	}
	if _, err := UsernameLinkQrCode("https://example.com", 256); err == nil {
		t.Fatal("expected error for non-signal link")
	}

	if _, err := readUsernameInfo(dir, "+15555550123"); err != ErrAccountNotFound {
		t.Fatalf("expected ErrAccountNotFound, got %v", err)
	}

	// No username stored: empty strings, no error.
	os.WriteFile(filepath.Join(data, "123"), []byte(`{"version":11,"username":null}`), 0600)
	info, err = readUsernameInfo(dir, "c0ffee00-1270-4dfc-8b14-95635d60713c")
	if err != nil || info.Username != "" || info.UsernameLink != "" {
		t.Fatalf("got %+v %v", info, err)
	}

	// A path that tries to leave the data folder is refused.
	os.WriteFile(filepath.Join(data, "accounts.json"), []byte(`{"accounts":[{"path":"../secret","uuid":"c0ffee00-1270-4dfc-8b14-95635d60713c"}]}`), 0600)
	if _, err := readUsernameInfo(dir, "c0ffee00-1270-4dfc-8b14-95635d60713c"); err != ErrAccountNotFound {
		t.Fatalf("expected refusal, got %v", err)
	}
}
