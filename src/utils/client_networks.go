package utils

import (
	"errors"
	"net"
	"strings"
)

// ParseNetworks parses a comma-separated list of CIDRs (for example
// "127.0.0.0/8,::1/128,172.30.32.0/23"). Single addresses are accepted too.
func ParseNetworks(s string) ([]*net.IPNet, error) {
	var nets []*net.IPNet
	for _, part := range strings.Split(s, ",") {
		part = strings.TrimSpace(part)
		if part == "" {
			continue
		}
		if !strings.Contains(part, "/") {
			ip := net.ParseIP(part)
			if ip == nil {
				return nil, errors.New("invalid address " + part)
			}
			if ip.To4() != nil {
				part += "/32"
			} else {
				part += "/128"
			}
		}
		_, n, err := net.ParseCIDR(part)
		if err != nil {
			return nil, err
		}
		nets = append(nets, n)
	}
	if len(nets) == 0 {
		return nil, errors.New("no networks given")
	}
	return nets, nil
}

// RemoteAddrAllowed reports whether the TCP peer address (host:port, as in
// http.Request.RemoteAddr) is inside one of the networks. It deliberately ignores
// X-Forwarded-For and similar headers, which a client can set to anything.
func RemoteAddrAllowed(remoteAddr string, nets []*net.IPNet) bool {
	host, _, err := net.SplitHostPort(remoteAddr)
	if err != nil {
		host = remoteAddr
	}
	ip := net.ParseIP(host)
	if ip == nil {
		return false
	}
	for _, n := range nets {
		if n.Contains(ip) {
			return true
		}
	}
	return false
}
