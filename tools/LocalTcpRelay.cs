using System;
using System.Collections.Concurrent;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;

// Development-only byte relay. TLS and WebSocket framing pass through unchanged.
public sealed class KokeLocalTcpRelay : IDisposable
{
    private readonly TcpListener listener;
    private readonly CancellationTokenSource stop = new CancellationTokenSource();
    private readonly ConcurrentDictionary<int, TcpClient> clients =
        new ConcurrentDictionary<int, TcpClient>();
    private Task acceptTask;
    private int nextClientId;

    public KokeLocalTcpRelay(string lanAddress, int listenPort)
    {
        IPAddress address;
        if (!IPAddress.TryParse(lanAddress, out address) ||
            address.AddressFamily != AddressFamily.InterNetwork ||
            IPAddress.IsLoopback(address))
            throw new ArgumentException("A local LAN IPv4 address is required.");
        listener = new TcpListener(address, listenPort);
    }

    public void Start()
    {
        listener.Start(); // Fails immediately if the requested LAN port is occupied.
        acceptTask = AcceptLoop();
    }

    private async Task AcceptLoop()
    {
        while (!stop.IsCancellationRequested)
        {
            TcpClient incoming;
            try { incoming = await listener.AcceptTcpClientAsync().ConfigureAwait(false); }
            catch (ObjectDisposedException) { break; }
            catch (SocketException) { if (stop.IsCancellationRequested) break; throw; }
            Task ignored = RelayOne(incoming);
        }
    }

    private async Task RelayOne(TcpClient incoming)
    {
        int id = Interlocked.Increment(ref nextClientId);
        clients[id] = incoming;
        TcpClient target = new TcpClient();
        clients[-id] = target;
        try
        {
            await target.ConnectAsync(IPAddress.Loopback, 18766).ConfigureAwait(false);
            var upstream = incoming.GetStream();
            var downstream = target.GetStream();
            var toTv = upstream.CopyToAsync(downstream, 81920, stop.Token);
            var toPhone = downstream.CopyToAsync(upstream, 81920, stop.Token);
            await Task.WhenAny(toTv, toPhone).ConfigureAwait(false);
        }
        catch (Exception) { /* One connection failure must not stop other phones. */ }
        finally
        {
            incoming.Close();
            target.Close();
            TcpClient ignored;
            clients.TryRemove(id, out ignored);
            clients.TryRemove(-id, out ignored);
        }
    }

    public void Dispose()
    {
        stop.Cancel();
        listener.Stop();
        foreach (var client in clients.Values) client.Close();
        if (acceptTask != null)
        {
            try { acceptTask.Wait(2000); }
            catch (AggregateException) { }
        }
        stop.Dispose();
    }
}
