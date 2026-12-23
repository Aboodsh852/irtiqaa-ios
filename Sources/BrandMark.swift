import SwiftUI

/// The Al-Irtiqa logo as live vector parts, traced from the official artwork:
/// the green minaret, the open book above the word, the letter dots and the
/// indigo letters. Everything that loads or opens in the app is drawn from
/// these parts, so the brand itself does the waiting: the minaret fills with
/// green from its base to the tip of its spire, which is what «ارتقاء» means.
/// Coordinates are in a 400 × 215 box (the logo's own proportions).
enum ErteqaaMark {
    static let width: CGFloat = 400
    static let height: CGFloat = 215

    static let minaret = parse("M69.3 4C68.5 4.5 68.5 4.7 68.4 12.6C68.4 18.1 68.3 20.1 68.2 20.5C68 20.9 67.9 22.5 67.8 25.4C67.7 29.8 67.7 29.8 67.2 30.9C66.5 32.3 66.5 34 67.2 35.6C67.9 36.9 67.8 37.7 66.7 39.1C65.3 40.9 65.2 42.2 66.2 43.7C67.8 46 67.6 46.5 64.4 48.7C61.2 50.8 58.1 53.9 57 56C56.6 56.7 56.6 57 56.5 60.3C56.4 64.2 56.3 64.4 55.1 65.2C54.7 65.5 54 66 53.5 66.5C53 66.9 52.1 67.6 51.5 68C50.8 68.5 50.1 69.2 49.7 69.8C49.3 70.3 48.1 71.7 47 72.8C45.7 74.1 44.9 75.1 44.4 75.9C44.1 76.6 43.4 77.9 42.8 78.8C41.4 81.4 40.4 84.1 39.9 86.3C39.7 87.4 39.4 88.7 39.2 89.2C39 89.7 38.8 90.8 38.7 91.6C38.6 92.5 38.4 93.4 38.1 93.9C37.8 94.8 37.8 94.8 37.7 115.8C37.6 132.6 37.5 137 37.4 137.4C37.1 138.1 35.9 139.2 34.8 140C32.9 141.3 28.9 145.5 28.4 146.8C28.2 147.1 27.7 148.4 27.1 149.6C24.6 154.6 24.2 156.2 23.8 161.3C23.7 163.3 22.8 167.4 22.3 168.3C22 168.9 21.5 169 19.3 169C14.4 169 14.4 169.1 12.6 172.5C11.9 173.9 11 175.5 10.7 175.9C10 176.8 8.3 179.6 7.8 180.7C7.4 181.5 6.3 183.4 5.1 185.1C3.5 187.5 3.5 189 5.1 189.6C5.2 189.6 20.8 189.7 39.6 189.7C77.7 189.7 74.4 189.8 74.9 188.6C75.3 187.9 75.3 170.9 74.9 170.2C74.4 169.1 75 169.1 61.3 169.1C47.1 169.2 45.7 169.1 45 168.4C44.3 167.7 44.3 162.5 45.1 160.5C45.8 158.9 47.9 156.7 49.6 155.7C51.7 154.6 55.4 155.1 57.9 157C59.7 158.4 60.5 158.8 61.2 158.8C62 158.8 66.4 154.6 70.5 149.8C71.3 148.8 72.5 147.6 73 147.2C74.7 145.9 74.7 145.2 73.1 143.8C72.6 143.3 71.6 142.5 71.1 142C69.2 140.2 67.3 139 64.8 137.8C61.1 136 60.5 135.7 59.8 135.5C58.6 135.1 58.7 136.8 58.7 114.1C58.7 93.6 58.7 93.6 59.1 91.7C60 88.1 62.2 84.5 64.4 82.9C67.4 80.6 71.5 80 74.2 81.4C76.1 82.4 79.1 85.5 79.7 87.1C80 87.7 80.5 88.9 80.8 89.6C81.1 90.4 81.4 91.5 81.6 92.5C81.7 93.4 82 94.7 82.2 95.5C82.7 96.9 82.7 96.9 82.7 107.2C82.7 112.8 82.8 118.7 82.9 120.3C82.9 121.8 83.1 126.9 83.2 131.7C83.4 142.4 83.4 143.6 83.6 143.9C83.7 144 83.8 146.9 83.9 150.3C83.9 153.6 84.1 157.3 84.2 158.4C84.2 159.5 84.3 166.2 84.3 173.2C84.4 187.5 84.3 187.1 85.5 187.6C86.5 188 99.2 188 100 187.6C100.9 187.1 100.9 187.2 101 179C101.1 172.7 101.2 171.2 101.4 170.4C101.6 169.5 101.7 168.1 101.7 159.6C101.7 149.7 101.7 149.7 102.1 148.5C102.6 146.9 102.6 139.1 102 136.9C101.5 134.8 101.5 131.3 102.1 129.2C102.8 127 102.9 96.1 102.2 94.4C101.9 93.6 101.8 92.9 101.7 90.9C101.5 88.1 100.9 85.4 99.8 83C99.5 82.3 99 81.1 98.8 80.3C98.4 78.5 97.6 77.1 94.6 73C92.2 69.7 91.1 68.8 86.3 65.7C84.2 64.4 84.3 64.5 84.3 61.8C84.4 59.4 84.4 59.4 83.6 57.1C82.5 53.8 82.4 53.7 80.6 52.5C80.1 52.2 79.1 51.2 78.2 50.3C77 49.1 76.3 48.5 75.5 48.1C73.7 47.1 73.3 45.8 74.2 43.7C75.1 41.7 74.9 40.1 73.5 38.3C72.6 37 72.6 36.4 73.5 35.1C74.5 33.7 74.4 33.2 72.9 30.6C72.4 29.8 72.4 29.8 72.3 21.8C72.2 14 72.2 13.1 71.6 10.4C71.4 9.8 71.2 8.2 71.2 6.9C71.1 4 70.6 3.3 69.3 4")
    static let dots = parse("M156.3 75C152.1 76.4 150.4 77.5 148.1 80.7C146 83.6 147.1 90.2 150.3 92.9C152.8 95 154.8 95.9 157.3 95.9C159.6 95.9 159.6 95.9 163 94.2C164.6 93.4 166.6 90.7 167.1 88.6C167.5 87 167.4 82.2 166.8 81.1C166.4 80.2 164 77.6 162.8 76.8C161.3 75.7 157.5 74.6 156.3 75M213.7 75C213.5 75.1 212.6 75.4 211.8 75.7C211 76 210.1 76.4 209.6 76.6C208.6 77 206.4 79.4 205.2 81.4C204.3 83.2 204 86.6 204.8 88.1C206.9 92.3 207.8 93.3 210.7 94.8C213.3 96.1 216.3 96.3 218.1 95.3C221.8 93.4 224.1 90.8 224.7 87.8C224.8 87.2 225 86.5 225.1 86.2C225.4 85.5 225.4 84.5 225 83.5C224.8 83 224.6 82.3 224.5 81.9C224.2 80.6 221.4 77.5 219.8 76.5C218 75.5 214.9 74.7 213.7 75M155.3 97.8C152.9 98.4 149.2 101.3 148.2 103.4C147.3 105.2 147 110.7 147.7 112.1C148.9 114.4 151.6 116.6 154.4 117.7C157 118.7 157.4 118.7 160.1 117.8C162.6 117 162.8 116.9 164.8 114.8C167.2 112.2 167.4 111.8 167.4 108.3C167.4 104.8 167.4 104.7 166 102.6C164.3 100.1 163.4 99.4 159.6 98C158.8 97.7 156.1 97.6 155.3 97.8M212.7 99.2C212.1 99.4 211 99.8 210.3 100.1C208.4 100.8 206.7 102.6 205.1 105.7C204.1 107.6 204 111.6 205 112.9C205.2 113.3 205.9 114.2 206.5 115C209.1 118.8 212.2 120 217.3 119.1C221.2 118.5 224.6 114.3 225.1 109.5C225.4 106.4 222.6 101.7 219.6 100.4C215.7 98.7 214.6 98.5 212.7 99.2")
    static let book = parse("M367 23.4C366.4 23.6 365.3 23.9 364.6 24C363.9 24.1 362.9 24.4 362.2 24.8C361.5 25.1 360.6 25.4 360.1 25.5C359.7 25.6 358.9 25.9 358.4 26.2C357.8 26.4 356.5 26.9 355.3 27.1C354.2 27.4 352.9 27.8 352.4 28C352 28.2 351.1 28.4 350.5 28.5C349.9 28.6 349 28.8 348.5 29C348 29.2 347.3 29.4 346.9 29.5C346.4 29.6 345.5 29.9 344.8 30.2C343.7 30.8 340.1 31.5 338.8 31.5C338.5 31.5 337.8 31.7 337.2 32C336.4 32.3 335.7 32.5 334.8 32.6C333.7 32.7 333.1 32.8 332 33.3C331.2 33.7 330.2 34.1 329.8 34.2C326.9 34.9 322.2 38.6 319.6 42.3C318.6 43.6 316.8 48.2 316.7 49.8C316.4 52.3 315.7 52.7 313.6 51.6C313 51.2 312 50.9 311.3 50.8C310.6 50.6 309.6 50.3 309.1 50.1C307.8 49.3 304.9 49.4 303.3 50.1C302.6 50.4 301.7 50.7 301.1 50.7C300.6 50.8 299.8 51.1 299.2 51.4C298.7 51.6 297.9 52 297.3 52.2C295.3 52.9 292.4 55.1 288.9 58.5C286 61.3 282.2 64.8 281.5 65.3C281.3 65.4 280.7 66.1 280.1 66.8C279.5 67.6 278.5 68.5 277.9 69C276.3 70.2 273.7 72.4 271.4 74.7C269.4 76.6 267.9 77.8 265.9 79.1C262.8 81 262.1 83.6 263.8 86.8C264 87.3 264.3 88.2 264.4 88.9C264.6 89.5 264.9 90.6 265.1 91.3C266.2 94.4 265.6 95.9 262.4 98.1C259.4 100.2 258.8 101.1 258.8 103.5C258.8 107.2 260.1 109.4 263.2 111C265.1 112 265.8 112 267.6 110.8C268.4 110.3 269.3 109.7 269.7 109.5C270.1 109.2 270.7 108.8 271.1 108.5C271.5 108.2 273 107.1 274.6 106.1C281.7 101.3 285.2 98.9 287.1 97.5C290.8 94.7 295 91.8 298.4 89.5C299.2 89 300.5 88.1 301.3 87.5C302.1 86.9 303.2 86.2 303.7 85.9C304.3 85.6 305.2 84.8 305.8 84.3C308.5 81.7 310.1 81.1 311.7 82C313.6 83.2 316.2 84.5 316.9 84.7C317.4 84.8 318.3 85.1 318.9 85.4C320.2 85.9 324.6 86.1 326.3 85.6C330.8 84.3 334.4 82.3 337.2 79.5C340.8 75.8 341.8 74.1 342.1 71.2C342.3 70.1 342.5 69 342.8 68.2C343.3 66.9 343.3 66.6 343.3 65.1C343.3 63 343.4 62.9 344.8 62.3C345.3 62.1 346.1 61.8 346.6 61.5C347 61.3 347.7 61 348.1 60.8C348.5 60.7 349.2 60.4 349.7 60.2C350.9 59.5 354.1 58.2 354.8 58.1C355 58 355.8 57.6 356.5 57.2C358.2 56.2 360.3 55.4 362 55C362.8 54.8 363.9 54.4 364.7 54C366.2 53.2 369.7 51.6 371.2 51.1C371.8 50.9 373.2 50.3 374.3 49.7C375.5 49.2 377.1 48.5 377.8 48.2C378.6 48 379.9 47.4 380.8 47C381.6 46.6 382.9 46 383.8 45.7C385.1 45.2 386.3 44.7 389.4 43.2C390.7 42.7 393.1 40.5 393.4 39.7C394 38.2 393.6 35.9 392.6 34.6C392.3 34.2 391.7 33.4 391.4 32.9C390.4 31.4 387.8 29.7 386.6 29.7C386.4 29.7 385.7 29.9 385 30.3C381.7 31.9 379.8 32.3 378.5 31.7C377.1 31 374.3 28.3 372.9 26.3C370.5 22.9 369.6 22.5 367 23.4M366.6 32.6C365.8 32.8 364.8 33.2 364.3 33.4C363.8 33.6 363.3 33.8 363.1 33.8C361.9 33.8 357.2 35.2 354.8 36.3C354.1 36.6 353.3 36.9 353 36.9C352.7 37 351.9 37.2 351.3 37.5C350.7 37.8 349.9 38 349.4 38.1C349 38.1 348.3 38.3 348 38.3C347.7 38.4 346.9 38.6 346.2 38.7C345.6 38.7 344.7 39 344.3 39.2C343.9 39.3 343.2 39.6 342.7 39.7C342.3 39.8 341.4 40.1 340.8 40.3C339.8 40.8 339.4 40.9 337.6 41C335.1 41.2 334.9 41.3 332.7 42.4C328.6 44.6 326.8 46.3 324.7 49.9C323.4 52.3 323.4 52.3 323.4 55.3C323.4 58.2 323.4 58.3 323.9 59.3C324.5 60.7 324.7 63.4 324.3 64.3C323.4 66 320.2 65.6 318.9 63.7C317.9 62.3 314.7 59.7 312.7 58.8C311.3 58.2 304.7 58.3 302.9 59.1C302.1 59.4 301.1 59.7 300.8 59.8C300.5 59.9 300 60.2 299.7 60.5C299.5 60.8 298.8 61.4 298.2 61.8C296.8 62.7 293.5 65.9 292.3 67.3C291.8 67.8 290.9 68.7 290.2 69.2C289.5 69.8 288.5 70.6 287.9 71.1C287.4 71.7 286 72.9 284.8 74C283.7 75 282.5 76.1 282.1 76.5C281.7 76.9 280.5 77.9 279.4 78.8C277.4 80.4 273.4 83.9 271.8 85.4C270.8 86.2 270.8 86.4 271.2 88.7C271.7 91.1 272.1 91.3 273.7 90C274.2 89.6 274.8 89.2 275.1 89C275.3 88.9 276.2 88.3 277 87.8C277.8 87.2 278.8 86.5 279.3 86.3C279.8 86 280.5 85.4 281 85C282.4 83.9 283.1 83.3 284.4 82.5C285.1 82.2 286.2 81.4 286.9 80.8C287.7 80.2 289.6 78.9 291.1 78C292.7 77 294.8 75.5 295.8 74.6C296.8 73.8 298.1 72.8 298.7 72.5C299.3 72.2 300.2 71.5 300.8 71C301.3 70.5 302.3 69.8 303 69.4C303.6 69.1 304.6 68.5 305.1 68C307.7 65.7 310.6 66.3 314.3 70.2C316.3 72.2 316.8 72.4 320.2 72.4C323.9 72.4 325.1 71.9 328.6 69.2C331.3 67.1 331.4 66.6 331.3 60C331.2 54.8 331.2 54.2 332 53.4C332.5 52.9 340.3 49 342.2 48.3C344.4 47.6 346.8 46.5 347.7 46C348.1 45.7 348.9 45.4 349.4 45.2C350 45.1 350.8 44.8 351.3 44.5C351.8 44.3 353.2 43.8 354.3 43.3C355.4 42.9 356.8 42.3 357.4 41.9C358.1 41.6 359.1 41.2 359.8 41C360.5 40.8 361.9 40.2 363 39.6C364 39.1 365.9 38.3 367.1 37.9C371.8 36.3 372.4 35.3 369.8 32.9C368.9 32 368.6 32 366.6 32.6")
    static let letters = parse("M392.9 50C390.8 51.4 383.2 55.1 381.7 55.6C379.7 56.2 378.3 57.4 377.9 58.8C377.5 60.2 377.5 121.2 378 123.2C378.2 124.3 378.2 128 378.3 154.9C378.3 187.6 378.3 185.8 379.1 186.5C379.8 187.1 380.6 187.2 387.8 187.2C395.7 187.2 395.6 187.2 396.3 185.9C396.9 184.7 396.9 103.7 396.2 101.6C395.7 100 395.8 98.3 396.4 94.5C396.9 92 396.7 49.7 396.3 49.2C395.7 48.5 394.9 48.7 392.9 50M363.3 68C363.1 68.2 362.6 68.5 362.2 68.7C361.9 69 361.2 69.2 360.7 69.3C359.6 69.5 359.4 69.6 358.1 70.5C357.5 71 356.4 71.5 355.8 71.8C355.1 72.1 353.6 72.8 352.4 73.4C351.2 74 349.6 74.9 348.9 75.3C347.3 76.1 346.7 76.5 346.4 77.3C346 78.2 346.1 140.5 346.4 142.7C346.8 144.7 347 162 346.7 163.6C346.1 166.5 344.4 168.7 342.1 169.4C341.4 169.5 340.3 169.9 339.5 170.2C337.6 170.8 334 170.9 333.3 170.3C332.5 169.7 332.5 170.8 332.5 128.5C332.5 84.7 332.6 87.3 331.6 87.1C330.9 86.9 329.9 87.3 328.5 88.1C327.9 88.5 326.3 89.3 325.1 89.8C323.9 90.3 322.5 91 322.1 91.2C321.7 91.5 321 91.9 320.5 92.3C320 92.6 318.7 93.2 317.5 93.6C315.2 94.5 314.1 95.3 313.8 96.3C313.7 96.7 313.7 108.9 313.7 133C313.7 167 313.6 169.1 313.4 169.7C312.9 170.7 312.6 170.7 307.8 170.8C302.4 170.9 302 171.1 300.2 175.5C299.8 176.4 298.8 178.3 298.1 179.6C294 186.7 293.9 187.7 297.7 187.4C298.9 187.2 302.7 187.2 307.2 187.2C343.1 187.1 345.2 187.1 348.7 185.8C353.3 184.3 356.2 182.3 359.5 178.6C361.6 176.2 361.8 175.8 363.4 171.8L364.6 168.9 364.6 123.3C364.6 77.7 364.6 77.7 365.2 76.4C366 74.3 366.1 69.4 365.3 68.4C364.8 67.9 363.9 67.7 363.3 68M283 114.4C281.9 114.8 280.6 115.5 279.3 116.2C278.5 116.7 277.4 117.2 276.8 117.3C276.2 117.5 275 118.1 274 118.6C273 119.1 271.6 119.7 270.7 120C269 120.6 267.1 121.7 266.6 122.4C266.3 122.9 266.3 122.9 266.2 153.3C266.1 183.8 266.1 183.8 265.7 185C264.9 187.5 264.2 188.5 261.3 191.7C260.1 192.9 257.5 194.4 255.6 194.9C254.9 195.1 253.8 195.5 253.3 195.7C251.7 196.2 246.5 196.1 244.7 195.4C244 195.2 242.8 194.9 242 194.8C241.2 194.7 240.1 194.5 239.5 194.3C238.9 194 237.9 193.7 237.3 193.6C236 193.3 235.2 192.9 233.8 192C232.8 191.3 230.6 190 229.9 189.6C228.1 188.7 226.8 189.9 227.7 191.5C228.7 193.2 230.2 196.3 230.8 197.6C231.1 198.4 231.8 199.9 232.3 200.9C232.9 201.9 233.6 203.4 233.8 204.3C235.3 208.3 237.7 209.9 243.3 210.7C244.1 210.8 245.4 211.1 246.2 211.4C248.5 212.1 259.5 212.2 261.2 211.4C261.8 211.2 262.9 210.9 263.8 210.7C266.9 210.3 271.7 207.8 274.4 205.3C275 204.8 275.8 204.1 276.3 203.8C276.8 203.4 277.5 202.6 278.1 201.9C278.6 201.2 279.5 199.9 280.2 199.1C281.6 197.3 282.6 195.2 283.2 193C283.4 192.2 283.7 191.1 284 190.5C284.3 189.7 284.5 189 284.6 187.8C284.7 186.7 285 185.7 285.2 185C285.8 183.6 285.9 127 285.4 125.2C285.1 124.2 285.1 123.3 285.4 121.3C285.8 119 285.6 115.3 285 114.7C284.5 114.2 283.7 114.1 283 114.4M225.4 125.1C225.1 125.2 224.3 125.5 223.8 125.7C223.2 125.8 222.2 126.2 221.5 126.5C220.8 126.8 219.6 127.1 218.9 127.3C217.1 127.6 216.6 127.7 214.3 128.7C213.4 129.2 212.2 129.6 211.6 129.7C209.6 130.2 209.8 128.5 209.6 147.2L209.5 163.6 208.4 165.8C207 168.8 206.3 169.3 203.8 169.6C203 169.7 202.3 170 201.7 170.3C200.8 170.8 200.8 170.8 191.3 170.7C179.7 170.7 180.1 170.8 181.6 168.1C182.4 166.4 183.1 164.2 183.3 162C183.4 161.1 183.7 160 184 159.2C184.9 157 184.9 152.4 183.9 149.7C183.7 149 183.3 147.1 183.1 145.5C182.8 143.8 182.5 142.4 182.4 142.1C182.2 141.8 181.9 141.2 181.6 140.7C181.3 140.2 180.7 139.2 180.2 138.5C179.8 137.8 179.1 136.7 178.8 136.1C177.4 133.6 174.1 130.7 170.4 128.7C167.7 127.3 167.4 127.2 166.1 126.9C165.4 126.8 164.4 126.5 163.9 126.2C162.4 125.5 151.3 125.5 149.9 126.2C149.4 126.5 148.5 126.8 147.8 126.9C145 127.5 142.3 129 139.5 131.5C135.9 134.9 135.8 135.1 135.1 136.3C134.7 137 134.1 138 133.7 138.6C132.1 140.7 131.1 143.7 130.8 146.6C130.7 147.6 130.5 148.9 130.3 149.6C130.1 150.2 129.9 151.2 129.7 151.7C129.3 153.1 129.5 157.1 130.1 158.9C130.3 159.7 130.6 161.1 130.7 162C130.9 164.1 131.3 165.7 132.4 167.9C134 171 135.2 170.7 117.6 170.8C101.4 170.8 102 170.8 101.4 171.9C101.1 172.5 101.1 179.2 101.3 183.8C101.5 187 101.4 186.9 104.2 186.9C105.3 186.9 109.2 187 112.8 187.1C120.6 187.3 150.7 187.2 152 187C153.4 186.7 160.9 186.8 162.3 187.1C164 187.4 199.5 187.4 201.7 187.1C202.4 187 204.3 186.8 205.8 186.8C214.5 186.5 221.8 181.7 225.9 173.5C227.4 170.6 227.3 171.7 227.3 146.9C227.4 129.3 227.3 125.4 227.1 125.2C226.8 124.9 226.1 124.8 225.4 125.1M154.6 143.1C152.3 143.8 149.4 146.6 148.8 148.6C147.9 151.4 147.6 154.5 147.9 155.8C148.1 156.3 148.3 157.4 148.4 158.3C148.6 159.4 148.8 160.2 149.2 160.9C149.5 161.4 149.9 162.4 150.1 163C151.4 166.4 154.8 169.8 157 169.8C157.6 169.8 159 169.1 160.2 168.1C161.4 167.2 163.4 164.3 164.1 162.5C164.3 161.9 164.7 161 164.9 160.6C165.1 160.1 165.4 159.3 165.5 158.7C165.6 158.2 165.8 157.2 166.1 156.6C167.2 153.9 165.8 148.3 163.3 145.5C161.6 143.5 157.1 142.2 154.6 143.1")

    static let minaretBounds = minaret.boundingRect
    static let bookBounds = book.boundingRect
    static let lettersBounds = letters.boundingRect

    /// Reads the traced outlines: absolute M, L, C and Z commands only.
    private static func parse(_ d: String) -> Path {
        var path = Path()
        var numbers: [CGFloat] = []
        var command: Character = "M"
        func flush() {
            switch command {
            case "M":
                var i = 0
                while i + 1 < numbers.count {
                    let point = CGPoint(x: numbers[i], y: numbers[i + 1])
                    if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    i += 2
                }
            case "L":
                var i = 0
                while i + 1 < numbers.count { path.addLine(to: CGPoint(x: numbers[i], y: numbers[i + 1])); i += 2 }
            case "C":
                var i = 0
                while i + 5 < numbers.count {
                    path.addCurve(to: CGPoint(x: numbers[i + 4], y: numbers[i + 5]),
                                  control1: CGPoint(x: numbers[i], y: numbers[i + 1]),
                                  control2: CGPoint(x: numbers[i + 2], y: numbers[i + 3]))
                    i += 6
                }
            case "Z":
                path.closeSubpath()
            default:
                break
            }
            numbers.removeAll(keepingCapacity: true)
        }
        var token = ""
        func endNumber() { if let value = Double(token) { numbers.append(CGFloat(value)) }; token = "" }
        for character in d {
            if character.isLetter {
                endNumber(); flush(); command = character
                if character == "Z" || character == "z" { path.closeSubpath(); command = " " }
            } else if character == " " || character == "," {
                endNumber()
            } else if character == "-" && !token.isEmpty {
                endNumber(); token = "-"
            } else {
                token.append(character)
            }
        }
        endNumber(); flush()
        return path
    }
}

private func ease(_ t: CGFloat) -> CGFloat {
    let x = min(max(t, 0), 1)
    return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
}
private func window(_ t: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat { min(max((t - from) / (to - from), 0), 1) }
private let evenOdd = FillStyle(eoFill: true)

/// The loading sign: the logo's minaret, faint, with green rising through it
/// from the base to the spire and leaving again from below, so the light keeps
/// climbing. A small glint answers at the tip each time the green arrives.
struct ErteqaaLoader: View {
    var size: CGFloat = 32
    var color: Color = Palette.brand
    var accent: Color = Palette.green
    var body: some View {
        TimelineView(.animation) { timeline in
            let phase = CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.5) / 1.5)
            Canvas { context, canvas in
                let bounds = ErteqaaMark.minaretBounds
                let k = canvas.height * 0.94 / bounds.height
                context.translateBy(x: (canvas.width - bounds.width * k) / 2 - bounds.minX * k,
                                    y: (canvas.height - bounds.height * k) / 2 - bounds.minY * k)
                context.scaleBy(x: k, y: k)
                context.fill(ErteqaaMark.minaret, with: .color(color.opacity(0.16)), style: evenOdd)
                let head = ease(window(phase, 0, 0.62)), tail = ease(window(phase, 0.38, 1))
                let top = bounds.maxY - bounds.height * head, bottom = bounds.maxY - bounds.height * tail
                if bottom > top {
                    var band = context
                    band.clip(to: Path(CGRect(x: bounds.minX - 2, y: top, width: bounds.width + 4, height: bottom - top)))
                    band.fill(ErteqaaMark.minaret, with: .color(accent), style: evenOdd)
                }
                let glint = min(max(1 - abs(phase - 0.66) / 0.14, 0), 1)
                if glint > 0 {
                    let r = 3.2 + 3 * glint
                    context.fill(Path(ellipseIn: CGRect(x: bounds.midX - r, y: bounds.minY + 1.5 - r, width: r * 2, height: r * 2)),
                                 with: .color(accent.opacity(glint)))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("جارٍ التحميل")
    }
}

/// The whole logo writing itself in: the minaret rises out of its base, the
/// word is written from right to left as Arabic is, its dots fall into place,
/// and the open book settles over the word. With `loop` a band of light then
/// keeps climbing the minaret, for screens that are still waiting.
struct ErteqaaMarkAnimated: View {
    var width: CGFloat
    var loop = false
    var intro = true
    var letterColor: Color = Palette.brand
    var markColor: Color = Palette.green
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let elapsed = CGFloat(timeline.date.timeIntervalSince(start))
            let t: CGFloat = (intro && !reduceMotion) ? min(elapsed / 1.45, 1) : 1
            let light: CGFloat = (loop && !reduceMotion && t >= 1)
                ? CGFloat(timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.9) / 1.9) : -1
            Canvas { context, canvas in
                let k = canvas.width / ErteqaaMark.width
                context.scaleBy(x: k, y: k)
                drawParts(&context, t: t, light: light)
            }
        }
        .frame(width: width, height: width * ErteqaaMark.height / ErteqaaMark.width)
        .accessibilityElement().accessibilityLabel("شعار الارتقاء")
        .onAppear { start = Date() }
    }

    private func drawParts(_ context: inout GraphicsContext, t: CGFloat, light: CGFloat) {
        // 1 · the minaret rises from its base.
        let m = ErteqaaMark.minaretBounds
        let rise = ease(window(t, 0, 0.42))
        var minaret = context
        minaret.clip(to: Path(CGRect(x: m.minX - 2, y: m.maxY - m.height * rise, width: m.width + 4, height: m.height * rise + 2)))
        minaret.fill(ErteqaaMark.minaret, with: .color(markColor), style: evenOdd)
        if light >= 0 {
            let y = m.maxY - (m.height + 40) * light + 20
            var band = context
            band.clip(to: Path(CGRect(x: m.minX - 2, y: y - 22, width: m.width + 4, height: 22)))
            band.fill(ErteqaaMark.minaret, with: .color(.white.opacity(0.38)), style: evenOdd)
        }
        // 2 · the word is written from right to left.
        let l = ErteqaaMark.lettersBounds
        let write = ease(window(t, 0.22, 0.78))
        var letters = context
        letters.clip(to: Path(CGRect(x: l.maxX - l.width * write - 2, y: l.minY - 2, width: l.width * write + 4, height: l.height + 4)))
        letters.fill(ErteqaaMark.letters, with: .color(letterColor), style: evenOdd)
        // 3 · the dots drop into place.
        let dot = window(t, 0.62, 0.86)
        if dot > 0 {
            var dots = context
            dots.translateBy(x: 0, y: -14 * (1 - ease(dot)))
            dots.fill(ErteqaaMark.dots, with: .color(markColor.opacity(dot)), style: evenOdd)
        }
        // 4 · the open book settles over the word.
        let land = window(t, 0.58, 1)
        if land > 0 {
            let e = ease(land), b = ErteqaaMark.bookBounds
            var book = context
            book.translateBy(x: 10 * (1 - e), y: -26 * (1 - e))
            book.translateBy(x: b.midX, y: b.midY)
            book.rotate(by: .degrees(-10 * (1 - e)))
            book.translateBy(x: -b.midX, y: -b.midY)
            book.fill(ErteqaaMark.book, with: .color(markColor.opacity(window(land, 0, 0.5))), style: evenOdd)
        }
    }
}

/// A full-area wait: the logo writes itself in, then its minaret keeps climbing.
struct BrandLoading: View {
    var text = "لحظة ونرتّبها لك…"
    var body: some View {
        VStack(spacing: 16) {
            ErteqaaMarkAnimated(width: 140, loop: true)
            Text(text).font(Palette.font(15)).foregroundStyle(Palette.muted)
        }.frame(maxWidth: .infinity).padding(32)
    }
}
