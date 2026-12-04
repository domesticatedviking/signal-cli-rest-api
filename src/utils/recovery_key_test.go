package utils

import (
	"strings"
	"testing"
)

func TestNormalizeRecoveryKey(t *testing.T) {
	raw := "abcd efgh ijkl mnop qrst uvwx yz01 2345 6789 abcd efgh ijkl mnop qrst uvwx yz01"
	key, err := NormalizeRecoveryKey(raw)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if len(key) != 64 || strings.Contains(key, " ") {
		t.Fatalf("bad normalized key %q", key)
	}
	if _, err := NormalizeRecoveryKey(raw + "x"); err == nil {
		t.Fatal("expected error for 65 characters")
	}
	if _, err := NormalizeRecoveryKey("short"); err == nil {
		t.Fatal("expected error for short key")
	}
}

func TestIsTotp(t *testing.T) {
	if !IsTotp("123456") || IsTotp("12345") || IsTotp("12345a") {
		t.Fatal("IsTotp misclassified input")
	}
}

func TestRedactCliArgs(t *testing.T) {
	in := []string{"-a", "x", "register", "--recovery-key", "SECRET", "--totp", "123456"}
	out := RedactCliArgs(in)
	if strings.Contains(strings.Join(out, " "), "SECRET") || strings.Contains(strings.Join(out, " "), "123456") {
		t.Fatalf("secrets leaked: %v", out)
	}
	if in[4] != "SECRET" {
		t.Fatal("input was modified")
	}
}

func TestRedactJsonRpc(t *testing.T) {
	s := `{"method":"register","params":{"recovery-key":"SECRET","totp":"123456","account":"a"}}`
	r := RedactJsonRpc(s)
	if strings.Contains(r, "SECRET") || strings.Contains(r, "123456") || !strings.Contains(r, `"account":"a"`) {
		t.Fatalf("bad redaction: %s", r)
	}
}
