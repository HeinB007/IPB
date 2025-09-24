MetaMask Integration TODOs (IPB tokenURI via URL)

Goal
- Ensure MetaMask (and other wallets/marketplaces) render IPB NFTs reliably while keeping on‑chain bytecode small. The contract now returns a URL from `tokenURI`, not an on‑chain Base64 JSON.

What tokenURI returns
- `tokenURI(tokenId)` returns `parcels[tokenId].url`.
- This must point to a valid ERC‑721 metadata JSON document (not an HTML page).

Required JSON schema (wallet‑friendly)
- Minimal fields MetaMask and most wallets expect:
  - name: string (e.g., "Interplanetary Billboard #123")
  - description: string (short OK)
  - image: string (HTTPS or ipfs:// link to the image)
  - attributes: array of objects (optional, recommended)

Example JSON
{
  "name": "Interplanetary Billboard Parcel #1",
  "description": "8192x8192 genesis parcel in IPB.",
  "image": "ipfs://bafy.../image.png",
  "external_url": "https://interplanetary-billboard.example/parcel/1",
  "attributes": [
    {"trait_type": "Width", "value": 8192},
    {"trait_type": "Height", "value": 8192},
    {"trait_type": "X1", "value": 0},
    {"trait_type": "Y1", "value": 0},
    {"trait_type": "X2", "value": 8192},
    {"trait_type": "Y2", "value": 8192}
  ]
}

Hosting options
- IPFS (preferred):
  - Set `url` to `ipfs://<CID>/metadata.json`.
  - Ensure the gateway you use for testing works, but keep the canonical URL as `ipfs://`.
- HTTPS CDN / static hosting:
  - Set `url` to an HTTPS path (e.g., `https://cdn.example.com/ipb/1.json`).
  - Serve with `Content-Type: application/json`.

Contract field mapping
- `parcels[tokenId].url` -> metadata JSON URL (what tokenURI returns).
- `parcels[tokenId].mediaUrl` -> image URL used by UIs and recommended to mirror in the metadata JSON `image` field.
- `parcels[tokenId].name`, `description` -> optional convenience fields; not read by tokenURI anymore.
- `parcels[tokenId].contentHash` -> integrity fingerprint for (url, mediaUrl, name, description). Clients/frontends can compute/verify.

Updating metadata (owner/tenant request + admin approval)
1) Set/confirm admin:
   - `mediaUpdateAdmin` should be a trusted EOA.
   - Optionally adjust `mediaUpdateFeeNative`.
2) Owner or active tenant submits a request via exec op=13 `_requestMediaUpdate`:
   - siteURL = metadata JSON URL (this is what tokenURI will return)
   - imageURL = image URL (ipfs:// or HTTPS)
   - name, description
   - contentHash = keccak256(abi.encode(imageURL, siteURL, name, description))
3) `mediaUpdateAdmin` calls `approveMediaUpdate(tokenId)` to apply fields and emit events.
4) If necessary, `rejectMediaUpdate` or `expireMediaUpdate` clears pending requests.

Notes for MetaMask compatibility
- ERC‑721 Metadata interface (0x5b5e139f) is supported by the contract.
- tokenURI must return a single string URL. Wallets fetch it via HTTP/IPFS and parse JSON.
- The `image` field should be a direct link that resolves quickly. PNG/JPG/GIF work widely; SVG and MP4 support vary.
- For IPFS, some wallets handle `ipfs://` natively; others rely on gateways. Keeping ipfs:// canonical is still recommended.

Operational checklist
- [ ] Decide on hosting (IPFS or HTTPS) and publish metadata per tokenId.
- [ ] Ensure each parcel’s `url` is set to the JSON metadata URL via the media update flow.
- [ ] Ensure each parcel’s `mediaUrl` points to the image used in the metadata `image` field.
- [ ] Verify JSON is valid and served with `application/json`.
- [ ] Verify a few tokenURIs using `cast call` or a block explorer, confirm URLs fetch and render in MetaMask.
- [ ] Monitor and cache: set reasonable CDN headers (if HTTPS) or rely on IPFS pinning for permanence.

Testing tips
- Read tokenURI: `cast call <IPB_address> "tokenURI(uint256)" 1`
- Curl the URL and validate JSON: `curl -I <url>` then `curl <url> | jq`.
- Add the NFT to MetaMask: import the contract and check that the image renders.

Optional enhancements
- BaseURI pattern: Add a global `baseURI` and return `string.concat(baseURI, tokenId)` to avoid per-token URLs on-chain.
- Renderer separation: Keep tokenURI as URL, but host a serverless renderer that constructs metadata dynamically from subgraph/state as needed.

Caveats
- Returning data URIs from tokenURI does work, but it increases bytecode and adds complexity. Returning a clean URL is simpler and widely compatible.
- Ensure metadata URLs are stable; frequent renames break caching and marketplace indexing.

MetaMask Image Behavior and Requirements

- MetaMask (and most wallets) call `tokenURI(tokenId)`, fetch the returned URL, parse the JSON, and display the `image` field from that JSON.
- Our contract now returns `parcels[tokenId].url` for `tokenURI`. Therefore, the JSON at that URL must contain an `image` field.
- Ensure the off-chain JSON `image` field mirrors the on-chain `parcels[tokenId].mediaUrl` so UIs remain consistent.

Reliable Path (Recommended)
- Keep `mediaUrl` on-chain as the canonical image link.
- Ensure your metadata JSON served at `parcels[tokenId].url` includes: `"image": parcels[tokenId].mediaUrl`.
- Keep using the media update flow (op=13 -> admin approve) to update both `url` (metadata JSON URL) and `mediaUrl` (image URL) together with a `contentHash` for integrity.

Alternatives (Not Recommended)
- Returning `mediaUrl` directly from `tokenURI` (as a raw image URL) is non-standard; many wallets expect a JSON document and may not render correctly.
- Building Base64 JSON on-chain works but greatly increases bytecode and is brittle. We’ve removed this for size and simplicity.

Best Practice Summary
- tokenURI returns a metadata URL.
- Metadata JSON includes a valid `image` field (HTTPS or `ipfs://`).
- `mediaUrl` on-chain should match the `image` field in the JSON.

Optional Convenience Endpoints (if desired)
- Add a lightweight `imageURI(uint256 tokenId)` view that returns `parcels[tokenId].mediaUrl` for frontends.
- Consider a global `baseURI` + `tokenId` pattern to avoid storing per-token URLs on-chain; host JSON at `<baseURI>/<tokenId>.json`.
