package utils

import "testing"

func TestRemoteAddrAllowed(t *testing.T) {
	nets, err := ParseNetworks("127.0.0.0/8, ::1/128, 172.30.32.0/23, 10.0.0.5")
	if err != nil {
		t.Fatal(err)
	}
	cases := map[string]bool{
		"127.0.0.1:5555":    true,
		"[::1]:5555":        true,
		"172.30.32.2:40000": true,
		"172.30.33.9:40000": true,
		"172.30.34.1:40000": false,
		"10.0.0.5:1":        true,
		"10.0.0.6:1":        false,
		"192.168.1.20:5000": false,
		"[fe80::1]:5000":    false,
		"garbage":           false,
	}
	for addr, want := range cases {
		if got := RemoteAddrAllowed(addr, nets); got != want {
			t.Errorf("%s: got %v, want %v", addr, got, want)
		}
	}
	if _, err := ParseNetworks("not-a-network"); err == nil {
		t.Error("expected error")
	}
	if _, err := ParseNetworks(" , "); err == nil {
		t.Error("expected error for empty list")
	}
}
