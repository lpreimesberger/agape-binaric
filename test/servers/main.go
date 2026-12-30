// Loopback servers for test/loopback.sh, one per rating or misbehaviour.
// Prints "name port" for each and runs until killed.
package main

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/binary"
	"fmt"
	"io"
	"math/big"
	"net"
	"time"
)

func serve(name string, h func(net.Conn)) {
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		panic(err)
	}
	fmt.Println(name, l.Addr().(*net.TCPAddr).Port)
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				return
			}
			go func() { defer c.Close(); h(c) }()
		}
	}()
}

type replay struct {
	net.Conn
	r io.Reader
}

func (p replay) Read(b []byte) (int, error) { return p.r.Read(b) }

func hello(c net.Conn) []byte {
	h := make([]byte, 5)
	if _, err := io.ReadFull(c, h); err != nil {
		return nil
	}
	b := make([]byte, binary.BigEndian.Uint16(h[3:]))
	if _, err := io.ReadFull(c, b); err != nil || len(b) < 6 {
		return nil
	}
	return append(h, b...)
}

func kexinit(banner, kex string) []byte {
	p := append([]byte{20}, make([]byte, 16)...)
	for i := 0; i < 10; i++ {
		s := "none"
		if i == 0 {
			s = kex
		}
		p = binary.BigEndian.AppendUint32(p, uint32(len(s)))
		p = append(p, s...)
	}
	p = append(p, 0, 0, 0, 0, 0)
	pad := 8 - (len(p)+5)%8 + 4
	o := []byte(banner + "\r\n")
	o = binary.BigEndian.AppendUint32(o, uint32(len(p)+pad+1))
	o = append(append(o, byte(pad)), p...)
	return append(o, make([]byte, pad)...)
}

func main() {
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	t := &x509.Certificate{SerialNumber: big.NewInt(1), NotAfter: time.Now().Add(time.Hour)}
	der, err := x509.CreateCertificate(rand.Reader, t, t, &key.PublicKey, key)
	if err != nil {
		panic(err)
	}
	cert := []tls.Certificate{{Certificate: [][]byte{der}, PrivateKey: key}}
	doTLS := func(min, max uint16, groups ...tls.CurveID) func(net.Conn) {
		cfg := &tls.Config{Certificates: cert, MinVersion: min, MaxVersion: max, CurvePreferences: groups}
		return func(c net.Conn) { tls.Server(c, cfg).Handshake() }
	}
	pq := doTLS(tls.VersionTLS12, tls.VersionTLS13)
	serve("tls_pq", pq)
	serve("tls_13", doTLS(tls.VersionTLS12, tls.VersionTLS13, tls.X25519))
	serve("tls_12", doTLS(tls.VersionTLS12, tls.VersionTLS12))
	serve("tls_11", doTLS(tls.VersionTLS11, tls.VersionTLS13))
	serve("tls_10pq", doTLS(tls.VersionTLS10, tls.VersionTLS13))
	serve("tls_10only", doTLS(tls.VersionTLS10, tls.VersionTLS10))
	serve("tls_ssl3", func(c net.Conn) {
		if h := hello(c); len(h) > 10 && h[9] == 3 && h[10] == 0 {
			b := append([]byte{0x16, 3, 0, 0, 42, 2, 0, 0, 38, 3, 0}, make([]byte, 32)...)
			c.Write(append(b, 0, 0, 0x0a, 0))
		} else {
			c.Write([]byte{0x15, 3, 0, 0, 2, 2, 40})
		}
	})
	serve("tls_legacyhang", func(c net.Conn) {
		h := hello(c)
		if len(h) > 10 && h[10] < 3 {
			time.Sleep(time.Minute)
			return
		}
		pq(replay{c, io.MultiReader(bytes.NewReader(h), c)})
	})
	serve("tls_silent", func(c net.Conn) { time.Sleep(time.Minute) })
	serve("tls_http", func(c net.Conn) { hello(c); io.WriteString(c, "HTTP/1.1 400 Bad Request\r\n\r\n") })
	ssh := func(banner, kex string) func(net.Conn) {
		return func(c net.Conn) {
			c.Write(kexinit(banner, kex))
			io.Copy(io.Discard, c)
		}
	}
	serve("ssh_mlkem", ssh("SSH-2.0-good", "mlkem768x25519-sha256,curve25519-sha256"))
	serve("ssh_plain", ssh("SSH-2.0-plain", "curve25519-sha256,ecdh-sha2-nistp256"))
	serve("ssh_sha1", ssh("SSH-2.0-old", "mlkem768x25519-sha256,diffie-hellman-group14-sha1"))
	serve("ssh_v1", ssh("SSH-1.99-ancient", "curve25519-sha256"))
	serve("ssh_escape", ssh("SSH-2.0-\x1b[31m\"\\evil", "curve25519-sha256"))
	serve("ssh_trickle", func(c net.Conn) {
		for {
			if _, err := c.Write([]byte("x")); err != nil {
				return
			}
			time.Sleep(200 * time.Millisecond)
		}
	})
	serve("ssh_flood", func(c net.Conn) {
		for {
			if _, err := c.Write(make([]byte, 65536)); err != nil {
				return
			}
		}
	})
	serve("plain", func(c net.Conn) {})
	fmt.Println("ready 0")
	select {}
}
