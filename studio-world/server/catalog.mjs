/** Demo shop — sponsor slots are placeholders for brand SKUs. */
export const SHOP = [
  { sku: 'furni_desk_pro', name: 'Producer Desk', kind: 'furni', price: 120, iso_base: 'desk' },
  { sku: 'furni_sofa_neon', name: 'Neon Sofa', kind: 'furni', price: 200, iso_base: 'loungeSofa' },
  { sku: 'gear_mic_sponsor', name: 'Sponsor Mic (demo)', kind: 'gear', price: 0, sponsor: true },
  { sku: 'clothes_hoodie_studio', name: 'Studio Hoodie', kind: 'clothes', price: 80 },
  { sku: 'room_skin_grunge', name: 'Grunge Wall Skin', kind: 'skin', price: 150 },
];

export function findSku(sku) {
  return SHOP.find((i) => i.sku === sku);
}
